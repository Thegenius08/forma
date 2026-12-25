import Foundation
import UIKit
import Vision

/// Risultato del riconoscimento locale di un alimento.
///
/// La pipeline iOS usa Vision su più ritagli della stessa foto (intera, centro e
/// oggetto saliente), aggrega le etichette e le confronta con lo stesso archivio
/// da 97 alimenti web più un supplemento iOS usato da FormaWeb. Non viene inviata alcuna immagine in rete.
struct FoodRecognitionCandidate: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let category: String
    let caloriesPer100g: Double
    let proteinPer100g: Double
    let carbsPer100g: Double
    let fatPer100g: Double
    let defaultPortionGrams: Double
    let aliases: [String]
    var score: Double = 0
    var reliability: Double = 0
    var matchedLabels: [String] = []

    var reliabilityLabel: String {
        switch reliability {
        case 0.75...: "Alta"
        case 0.50...: "Media"
        case 0.30...: "Bassa"
        default: "Molto bassa"
        }
    }

    /// Incertezza relativa da mostrare accanto alla stima. Una foto non misura
    /// peso, olio assorbito o ricetta: l'intervallo evita una falsa precisione.
    var calorieUncertainty: Double {
        min(0.45, 0.18 + (1 - reliability) * 0.25)
    }

    func estimate(grams: Double) -> FoodNutritionEstimate {
        let safeGrams = max(0, grams)
        let factor = safeGrams / 100
        let calories = caloriesPer100g * factor
        return FoodNutritionEstimate(
            grams: safeGrams,
            calories: calories,
            protein: proteinPer100g * factor,
            carbs: carbsPer100g * factor,
            fat: fatPer100g * factor,
            calorieRange: calories * (1 - calorieUncertainty)...calories * (1 + calorieUncertainty)
        )
    }

    func makeDraft(grams: Double) -> FoodDraft {
        let estimate = estimate(grams: grams)
        var draft = FoodDraft()
        draft.name = name
        draft.quantity = estimate.grams
        draft.unit = "g"
        draft.calories = estimate.calories.rounded()
        draft.protein = (estimate.protein * 10).rounded() / 10
        draft.carbs = (estimate.carbs * 10).rounded() / 10
        draft.fat = (estimate.fat * 10).rounded() / 10
        let percent = Int((reliability * 100).rounded())
        draft.notes = "Stima da foto (affidabilità \(reliabilityLabel.lowercased()), circa \(percent)%): verifica alimento, quantità e valori."
        return draft
    }
}

struct FoodNutritionEstimate: Equatable, Sendable {
    let grams: Double
    let calories: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let calorieRange: ClosedRange<Double>
}

struct FoodRecognitionResult: Identifiable, Sendable {
    let id = UUID()
    let candidates: [FoodRecognitionCandidate]
    let analyzedCrops: Int
}

struct FoodClassificationObservation: Equatable, Sendable {
    let identifier: String
    let confidence: Double
    /// Peso del ritaglio da cui proviene l'osservazione.
    var cropWeight: Double = 1
}

enum FoodRecognitionError: LocalizedError {
    case invalidImage
    case notRecognized

    var errorDescription: String? {
        switch self {
        case .invalidImage:
            "Immagine non valida."
        case .notRecognized:
            "Non ho riconosciuto un alimento con sufficiente affidabilità. Prova con una foto più ravvicinata, luminosa e con il piatto al centro."
        }
    }
}

enum FoodRecognitionService {
    static func recognize(image: UIImage) async throws -> FoodRecognitionResult {
        let observations = try await classify(image: image)
        let candidates = rank(observations: observations.observations)
        guard !candidates.isEmpty else { throw FoodRecognitionError.notRecognized }
        return FoodRecognitionResult(candidates: candidates, analyzedCrops: observations.cropCount)
    }

    /// Ranking puro e testabile: aggrega etichette Vision già ottenute.
    static func rank(observations: [FoodClassificationObservation], limit: Int = 3) -> [FoodRecognitionCandidate] {
        var byID: [String: FoodRecognitionCandidate] = [:]

        for observation in observations where observation.confidence >= 0.02 {
            let label = normalize(observation.identifier)
            guard !label.isEmpty, !genericLabels.contains(label) else { continue }

            let matches = catalog.compactMap { candidate -> (candidate: FoodRecognitionCandidate, alias: String, specificity: Double)? in
                guard let alias = candidate.aliases
                    .filter({ containsPhrase(label, phrase: normalize($0)) })
                    .max(by: { specificity(of: $0) < specificity(of: $1) }) else { return nil }
                return (candidate, alias, specificity(of: alias))
            }
            .sorted {
                if $0.specificity != $1.specificity { return $0.specificity > $1.specificity }
                return $0.candidate.name < $1.candidate.name
            }

            // Per una singola etichetta vince l'alias più specifico (es.
            // "apple pie" -> torta di mele, non mela; "eggplant" non contiene
            // la parola "egg"). Un secondo candidato molto vicino riceve solo
            // una frazione del punteggio, utile per le alternative.
            for (index, match) in matches.prefix(2).enumerated() {
                if index == 1, let first = matches.first, match.specificity < first.specificity - 0.75 {
                    continue
                }
                let exactness = label == normalize(match.alias) ? 1.0 : 0.92
                let rankFactor = index == 0 ? 1.0 : 0.35
                let contribution = observation.confidence * observation.cropWeight * exactness * rankFactor
                var candidate = byID[match.candidate.id] ?? match.candidate
                candidate.score += contribution
                if !candidate.matchedLabels.contains(label) {
                    candidate.matchedLabels.append(label)
                }
                byID[candidate.id] = candidate
            }
        }

        var ranked = byID.values
            .filter { $0.score >= 0.035 }
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                return $0.name < $1.name
            }

        guard let bestScore = ranked.first?.score, bestScore > 0 else { return [] }
        let secondScore = ranked.dropFirst().first?.score ?? 0
        for index in ranked.indices {
            let score = ranked[index].score
            let absolute = 1 - exp(-score * 1.8)
            let margin = index == 0 ? max(0, min(1, (bestScore - secondScore) / bestScore)) : max(0, min(1, score / bestScore))
            // Non è una probabilità calibrata su un dataset: è un indice di
            // affidabilità trasparente, basato su evidenza e distacco.
            ranked[index].reliability = min(0.98, absolute * (0.72 + 0.28 * margin))
        }
        return Array(ranked.prefix(max(1, limit)))
    }

    static var catalogCount: Int { catalog.count }

    // MARK: Vision

    private struct ClassificationBatch: Sendable {
        let observations: [FoodClassificationObservation]
        let cropCount: Int
    }

    private static func classify(image: UIImage) async throws -> ClassificationBatch {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ClassificationBatch, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    guard let normalized = normalizedImage(image), let cgImage = normalized.cgImage else {
                        throw FoodRecognitionError.invalidImage
                    }
                    let crops = makeCrops(from: cgImage)
                    var observations: [FoodClassificationObservation] = []
                    for crop in crops {
                        let request = VNClassifyImageRequest()
                        try VNImageRequestHandler(cgImage: crop.image, orientation: .up).perform([request])
                        observations.append(contentsOf: (request.results ?? []).map {
                            FoodClassificationObservation(
                                identifier: $0.identifier,
                                confidence: Double($0.confidence),
                                cropWeight: crop.weight
                            )
                        })
                    }
                    continuation.resume(returning: ClassificationBatch(observations: observations, cropCount: crops.count))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Rende l'orientamento EXIF esplicito e limita la dimensione per velocità/memoria.
    private static func normalizedImage(_ image: UIImage) -> UIImage? {
        let maxDimension: CGFloat = 1600
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxDimension / longest)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private struct Crop {
        let image: CGImage
        let weight: Double
    }

    private static func makeCrops(from image: CGImage) -> [Crop] {
        var crops = [Crop(image: image, weight: 1.0)]
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)

        // Ritagli quadrati centrale e ravvicinato: riducono tavolo/sfondo e
        // danno una seconda vista quando il piatto non riempie la foto.
        for (fraction, weight) in [(CGFloat(0.82), 0.90), (CGFloat(0.62), 0.78)] {
            let side = min(width, height) * fraction
            let rect = CGRect(x: (width - side) / 2, y: (height - side) / 2, width: side, height: side)
            if let cropped = image.cropping(to: rect.integral) {
                crops.append(Crop(image: cropped, weight: weight))
            }
        }

        // Oggetto saliente Vision, espanso per non tagliare il piatto.
        let saliency = VNGenerateObjectnessBasedSaliencyImageRequest()
        if (try? VNImageRequestHandler(cgImage: image, orientation: .up).perform([saliency])) != nil,
           let box = saliency.results?.first?.salientObjects?.max(by: { $0.confidence < $1.confidence })?.boundingBox {
            let expanded = box.insetBy(dx: -box.width * 0.18, dy: -box.height * 0.18)
            let rect = CGRect(
                x: max(0, expanded.minX) * width,
                y: max(0, 1 - expanded.maxY) * height,
                width: min(1, expanded.width) * width,
                height: min(1, expanded.height) * height
            ).integral
            if rect.width >= width * 0.25, rect.height >= height * 0.25,
               let cropped = image.cropping(to: rect) {
                crops.append(Crop(image: cropped, weight: 1.08))
            }
        }
        return crops
    }

    // MARK: Matching

    private static let genericLabels: Set<String> = [
        "food", "dish", "meal", "cuisine", "ingredient", "produce", "fruit",
        "vegetable", "meat", "dessert", "baked goods", "drink", "beverage",
        "plate", "bowl", "tableware", "restaurant", "breakfast", "lunch", "dinner"
    ]

    private static func normalize(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func containsPhrase(_ label: String, phrase: String) -> Bool {
        guard !phrase.isEmpty else { return false }
        return label == phrase || label.hasPrefix(phrase + " ") || label.hasSuffix(" " + phrase) || label.contains(" " + phrase + " ")
    }

    private static func specificity(of alias: String) -> Double {
        let normalized = normalize(alias)
        return Double(normalized.split(separator: " ").count) + Double(normalized.count) / 100
    }

    /// Archivio da 97 alimenti e stessi valori/porzioni di FormaWeb, più supplemento iOS
    /// (`web/web/food-data.js`): valori indicativi per 100 g.
    static let catalog: [FoodRecognitionCandidate] = [
        .init(id: "pizza_margherita", name: "Pizza margherita", category: "Primi e piatti", caloriesPer100g: 270, proteinPer100g: 11, carbsPer100g: 33, fatPer100g: 10, defaultPortionGrams: 320, aliases: ["pizza margherita", "margherita pizza", "pizza"]),
        .init(id: "pizza_condita", name: "Pizza con condimenti", category: "Primi e piatti", caloriesPer100g: 250, proteinPer100g: 12, carbsPer100g: 29, fatPer100g: 10, defaultPortionGrams: 320, aliases: ["topped pizza", "pepperoni pizza", "supreme pizza", "pizza with toppings"]),
        .init(id: "spaghetti_pomodoro", name: "Spaghetti al pomodoro", category: "Primi e piatti", caloriesPer100g: 150, proteinPer100g: 5, carbsPer100g: 27, fatPer100g: 3.5, defaultPortionGrams: 300, aliases: ["spaghetti with tomato sauce", "pasta with tomato sauce", "spaghetti", "pasta"]),
        .init(id: "spaghetti_ragu", name: "Spaghetti al ragù", category: "Primi e piatti", caloriesPer100g: 170, proteinPer100g: 8, carbsPer100g: 22, fatPer100g: 6, defaultPortionGrams: 300, aliases: ["spaghetti bolognese", "pasta bolognese", "bolognese", "spaghetti with meat sauce"]),
        .init(id: "spaghetti_carbonara", name: "Spaghetti alla carbonara", category: "Primi e piatti", caloriesPer100g: 190, proteinPer100g: 9, carbsPer100g: 21, fatPer100g: 8, defaultPortionGrams: 300, aliases: ["spaghetti carbonara", "pasta carbonara", "carbonara"]),
        .init(id: "pasta_pesto", name: "Pasta al pesto", category: "Primi e piatti", caloriesPer100g: 190, proteinPer100g: 6, carbsPer100g: 24, fatPer100g: 8, defaultPortionGrams: 250, aliases: ["pasta with pesto", "pesto pasta", "pesto"]),
        .init(id: "pasta_amatriciana", name: "Pasta all'amatriciana", category: "Primi e piatti", caloriesPer100g: 170, proteinPer100g: 7, carbsPer100g: 23, fatPer100g: 6, defaultPortionGrams: 280, aliases: ["pasta amatriciana", "amatriciana"]),
        .init(id: "lasagna", name: "Lasagna", category: "Primi e piatti", caloriesPer100g: 160, proteinPer100g: 9, carbsPer100g: 14, fatPer100g: 8, defaultPortionGrams: 300, aliases: ["lasagna", "lasagne"]),
        .init(id: "risotto", name: "Risotto", category: "Primi e piatti", caloriesPer100g: 170, proteinPer100g: 5, carbsPer100g: 28, fatPer100g: 4.5, defaultPortionGrams: 300, aliases: ["risotto"]),
        .init(id: "ravioli", name: "Ravioli", category: "Primi e piatti", caloriesPer100g: 190, proteinPer100g: 8, carbsPer100g: 25, fatPer100g: 6.5, defaultPortionGrams: 250, aliases: ["ravioli"]),
        .init(id: "gnocchi", name: "Gnocchi", category: "Primi e piatti", caloriesPer100g: 150, proteinPer100g: 5, carbsPer100g: 30, fatPer100g: 1.5, defaultPortionGrams: 250, aliases: ["gnocchi"]),
        .init(id: "tortellini", name: "Tortellini", category: "Primi e piatti", caloriesPer100g: 190, proteinPer100g: 9, carbsPer100g: 24, fatPer100g: 7, defaultPortionGrams: 250, aliases: ["tortellini"]),
        .init(id: "bruschetta", name: "Bruschetta", category: "Primi e piatti", caloriesPer100g: 220, proteinPer100g: 6, carbsPer100g: 30, fatPer100g: 8, defaultPortionGrams: 120, aliases: ["bruschetta"]),
        .init(id: "parmigiana", name: "Parmigiana di melanzane", category: "Primi e piatti", caloriesPer100g: 180, proteinPer100g: 7, carbsPer100g: 9, fatPer100g: 13, defaultPortionGrams: 250, aliases: ["eggplant parmigiana", "eggplant parmesan", "parmigiana"]),
        .init(id: "cotoletta", name: "Cotoletta alla milanese", category: "Primi e piatti", caloriesPer100g: 250, proteinPer100g: 18, carbsPer100g: 12, fatPer100g: 15, defaultPortionGrams: 180, aliases: ["breaded cutlet", "chicken cutlet", "schnitzel", "cotoletta", "milanese cutlet"]),
        .init(id: "caprese", name: "Caprese", category: "Primi e piatti", caloriesPer100g: 160, proteinPer100g: 10, carbsPer100g: 3, fatPer100g: 12, defaultPortionGrams: 200, aliases: ["caprese salad", "caprese"]),
        .init(id: "insalata_mista", name: "Insalata mista", category: "Primi e piatti", caloriesPer100g: 25, proteinPer100g: 1.5, carbsPer100g: 3, fatPer100g: 0.5, defaultPortionGrams: 150, aliases: ["mixed salad", "green salad", "lettuce salad", "salad"]),
        .init(id: "insalata_caesar", name: "Insalata Caesar", category: "Primi e piatti", caloriesPer100g: 170, proteinPer100g: 8, carbsPer100g: 8, fatPer100g: 12, defaultPortionGrams: 200, aliases: ["caesar salad"]),
        .init(id: "insalata_greca", name: "Insalata greca", category: "Primi e piatti", caloriesPer100g: 130, proteinPer100g: 5, carbsPer100g: 5, fatPer100g: 10, defaultPortionGrams: 200, aliases: ["greek salad"]),
        .init(id: "pollo_grigliato", name: "Petto di pollo grigliato", category: "Secondi e proteine", caloriesPer100g: 165, proteinPer100g: 31, carbsPer100g: 0, fatPer100g: 3.6, defaultPortionGrams: 180, aliases: ["grilled chicken", "chicken breast", "roast chicken", "chicken"]),
        .init(id: "bistecca", name: "Bistecca ai ferri", category: "Secondi e proteine", caloriesPer100g: 220, proteinPer100g: 26, carbsPer100g: 0, fatPer100g: 13, defaultPortionGrams: 220, aliases: ["beef steak", "filet mignon", "prime rib", "steak", "beef"]),
        .init(id: "salmone", name: "Salmone alla griglia", category: "Secondi e proteine", caloriesPer100g: 210, proteinPer100g: 22, carbsPer100g: 0, fatPer100g: 13, defaultPortionGrams: 180, aliases: ["grilled salmon", "salmon fillet", "salmon"]),
        .init(id: "prosciutto_crudo", name: "Prosciutto crudo", category: "Secondi e proteine", caloriesPer100g: 240, proteinPer100g: 26, carbsPer100g: 0, fatPer100g: 15, defaultPortionGrams: 80, aliases: ["prosciutto", "parma ham", "cured ham"]),
        .init(id: "prosciutto_cotto", name: "Prosciutto cotto", category: "Secondi e proteine", caloriesPer100g: 180, proteinPer100g: 20, carbsPer100g: 1, fatPer100g: 11, defaultPortionGrams: 80, aliases: ["cooked ham", "deli ham", "ham"]),
        .init(id: "mozzarella", name: "Mozzarella", category: "Secondi e proteine", caloriesPer100g: 250, proteinPer100g: 18, carbsPer100g: 2, fatPer100g: 19, defaultPortionGrams: 125, aliases: ["fresh mozzarella", "mozzarella"]),
        .init(id: "parmigiano", name: "Parmigiano", category: "Secondi e proteine", caloriesPer100g: 400, proteinPer100g: 33, carbsPer100g: 0, fatPer100g: 29, defaultPortionGrams: 30, aliases: ["parmigiano reggiano", "parmesan cheese", "parmesan", "parmigiano"]),
        .init(id: "uova", name: "Uova", category: "Secondi e proteine", caloriesPer100g: 150, proteinPer100g: 13, carbsPer100g: 1, fatPer100g: 10, defaultPortionGrams: 120, aliases: ["fried egg", "boiled egg", "scrambled eggs", "egg", "eggs"]),
        .init(id: "omelette", name: "Omelette", category: "Secondi e proteine", caloriesPer100g: 180, proteinPer100g: 12, carbsPer100g: 1, fatPer100g: 14, defaultPortionGrams: 150, aliases: ["omelette", "omelet"]),
        .init(id: "tofu", name: "Tofu", category: "Secondi e proteine", caloriesPer100g: 120, proteinPer100g: 12, carbsPer100g: 2, fatPer100g: 7, defaultPortionGrams: 150, aliases: ["tofu"]),
        .init(id: "lenticchie", name: "Lenticchie cotte", category: "Secondi e proteine", caloriesPer100g: 115, proteinPer100g: 9, carbsPer100g: 20, fatPer100g: 0.5, defaultPortionGrams: 200, aliases: ["lentils", "lentil"]),
        .init(id: "ceci", name: "Ceci cotti", category: "Secondi e proteine", caloriesPer100g: 160, proteinPer100g: 9, carbsPer100g: 27, fatPer100g: 2.6, defaultPortionGrams: 200, aliases: ["chickpeas", "chickpea", "garbanzo beans"]),
        .init(id: "fagioli", name: "Fagioli cotti", category: "Secondi e proteine", caloriesPer100g: 130, proteinPer100g: 9, carbsPer100g: 22, fatPer100g: 0.5, defaultPortionGrams: 200, aliases: ["kidney beans", "black beans", "beans"]),
        .init(id: "hamburger", name: "Hamburger", category: "Fast food e internazionali", caloriesPer100g: 260, proteinPer100g: 14, carbsPer100g: 28, fatPer100g: 11, defaultPortionGrams: 220, aliases: ["cheeseburger", "hamburger", "burger"]),
        .init(id: "patatine", name: "Patatine fritte", category: "Fast food e internazionali", caloriesPer100g: 310, proteinPer100g: 3.5, carbsPer100g: 41, fatPer100g: 15, defaultPortionGrams: 150, aliases: ["french fries", "fries"]),
        .init(id: "hotdog", name: "Hot dog", category: "Fast food e internazionali", caloriesPer100g: 250, proteinPer100g: 10, carbsPer100g: 24, fatPer100g: 13, defaultPortionGrams: 180, aliases: ["hot dog", "hotdog"]),
        .init(id: "club_sandwich", name: "Club sandwich", category: "Fast food e internazionali", caloriesPer100g: 250, proteinPer100g: 13, carbsPer100g: 23, fatPer100g: 12, defaultPortionGrams: 220, aliases: ["club sandwich"]),
        .init(id: "toast", name: "Toast al formaggio", category: "Fast food e internazionali", caloriesPer100g: 300, proteinPer100g: 14, carbsPer100g: 28, fatPer100g: 14, defaultPortionGrams: 180, aliases: ["grilled cheese sandwich", "cheese toast", "toast sandwich", "grilled cheese"]),
        .init(id: "fish_chips", name: "Fish and chips", category: "Fast food e internazionali", caloriesPer100g: 230, proteinPer100g: 12, carbsPer100g: 20, fatPer100g: 12, defaultPortionGrams: 300, aliases: ["fish and chips"]),
        .init(id: "sushi", name: "Sushi", category: "Fast food e internazionali", caloriesPer100g: 150, proteinPer100g: 7, carbsPer100g: 25, fatPer100g: 2.5, defaultPortionGrams: 250, aliases: ["sushi", "maki", "nigiri"]),
        .init(id: "sashimi", name: "Sashimi", category: "Fast food e internazionali", caloriesPer100g: 130, proteinPer100g: 22, carbsPer100g: 0, fatPer100g: 4, defaultPortionGrams: 150, aliases: ["sashimi"]),
        .init(id: "ramen", name: "Ramen", category: "Fast food e internazionali", caloriesPer100g: 110, proteinPer100g: 5, carbsPer100g: 15, fatPer100g: 3.5, defaultPortionGrams: 500, aliases: ["ramen", "noodle soup"]),
        .init(id: "riso_saltato", name: "Riso saltato", category: "Fast food e internazionali", caloriesPer100g: 170, proteinPer100g: 5, carbsPer100g: 28, fatPer100g: 4, defaultPortionGrams: 250, aliases: ["fried rice"]),
        .init(id: "gyoza", name: "Gyoza", category: "Fast food e internazionali", caloriesPer100g: 220, proteinPer100g: 8, carbsPer100g: 24, fatPer100g: 10, defaultPortionGrams: 180, aliases: ["gyoza", "potstickers", "dumplings"]),
        .init(id: "involtini", name: "Involtini primavera", category: "Fast food e internazionali", caloriesPer100g: 220, proteinPer100g: 5, carbsPer100g: 26, fatPer100g: 11, defaultPortionGrams: 150, aliases: ["spring rolls", "spring roll"]),
        .init(id: "falafel", name: "Falafel", category: "Fast food e internazionali", caloriesPer100g: 250, proteinPer100g: 10, carbsPer100g: 22, fatPer100g: 14, defaultPortionGrams: 150, aliases: ["falafel"]),
        .init(id: "hummus", name: "Hummus", category: "Fast food e internazionali", caloriesPer100g: 170, proteinPer100g: 8, carbsPer100g: 14, fatPer100g: 9, defaultPortionGrams: 100, aliases: ["hummus"]),
        .init(id: "tiramisu", name: "Tiramisù", category: "Dolci e colazione", caloriesPer100g: 290, proteinPer100g: 6, carbsPer100g: 30, fatPer100g: 17, defaultPortionGrams: 120, aliases: ["tiramisu"]),
        .init(id: "pannacotta", name: "Panna cotta", category: "Dolci e colazione", caloriesPer100g: 250, proteinPer100g: 3, carbsPer100g: 22, fatPer100g: 17, defaultPortionGrams: 120, aliases: ["panna cotta"]),
        .init(id: "cheesecake", name: "Cheesecake", category: "Dolci e colazione", caloriesPer100g: 320, proteinPer100g: 6, carbsPer100g: 25, fatPer100g: 22, defaultPortionGrams: 120, aliases: ["cheesecake"]),
        .init(id: "gelato", name: "Gelato", category: "Dolci e colazione", caloriesPer100g: 210, proteinPer100g: 4, carbsPer100g: 24, fatPer100g: 11, defaultPortionGrams: 100, aliases: ["ice cream", "frozen yogurt", "gelato"]),
        .init(id: "torta_mele", name: "Torta di mele", category: "Dolci e colazione", caloriesPer100g: 230, proteinPer100g: 3, carbsPer100g: 34, fatPer100g: 10, defaultPortionGrams: 120, aliases: ["apple pie"]),
        .init(id: "torta_cioccolato", name: "Torta al cioccolato", category: "Dolci e colazione", caloriesPer100g: 360, proteinPer100g: 5, carbsPer100g: 48, fatPer100g: 17, defaultPortionGrams: 100, aliases: ["chocolate cake"]),
        .init(id: "croissant", name: "Cornetto", category: "Dolci e colazione", caloriesPer100g: 410, proteinPer100g: 8, carbsPer100g: 45, fatPer100g: 22, defaultPortionGrams: 60, aliases: ["croissant", "brioche"]),
        .init(id: "pane", name: "Pane", category: "Dolci e colazione", caloriesPer100g: 270, proteinPer100g: 8.5, carbsPer100g: 55, fatPer100g: 1.5, defaultPortionGrams: 60, aliases: ["bread loaf", "baguette", "dinner roll", "bread"]),
        .init(id: "yogurt_bianco", name: "Yogurt bianco", category: "Dolci e colazione", caloriesPer100g: 65, proteinPer100g: 4, carbsPer100g: 4.7, fatPer100g: 3.2, defaultPortionGrams: 125, aliases: ["plain yogurt", "yogurt", "yoghurt"]),
        .init(id: "yogurt_greco", name: "Yogurt greco", category: "Dolci e colazione", caloriesPer100g: 95, proteinPer100g: 9, carbsPer100g: 4, fatPer100g: 5, defaultPortionGrams: 150, aliases: ["greek yogurt", "greek yoghurt"]),
        .init(id: "yogurt_frutta", name: "Yogurt alla frutta", category: "Dolci e colazione", caloriesPer100g: 90, proteinPer100g: 3.5, carbsPer100g: 13, fatPer100g: 2.5, defaultPortionGrams: 125, aliases: ["fruit yogurt", "strawberry yogurt"]),
        .init(id: "latte", name: "Latte", category: "Dolci e colazione", caloriesPer100g: 64, proteinPer100g: 3.3, carbsPer100g: 4.8, fatPer100g: 3.6, defaultPortionGrams: 200, aliases: ["glass of milk", "milk"]),
        .init(id: "cappuccino", name: "Cappuccino", category: "Dolci e colazione", caloriesPer100g: 40, proteinPer100g: 2, carbsPer100g: 4, fatPer100g: 1.8, defaultPortionGrams: 180, aliases: ["cappuccino", "cafe latte", "latte"]),
        .init(id: "caffe", name: "Caffè espresso", category: "Dolci e colazione", caloriesPer100g: 2, proteinPer100g: 0.1, carbsPer100g: 0.3, fatPer100g: 0, defaultPortionGrams: 30, aliases: ["cup of coffee", "espresso", "coffee"]),
        .init(id: "cioccolato", name: "Cioccolato", category: "Dolci e colazione", caloriesPer100g: 550, proteinPer100g: 7, carbsPer100g: 55, fatPer100g: 32, defaultPortionGrams: 20, aliases: ["chocolate bar", "chocolate"]),
        .init(id: "biscotti", name: "Biscotti", category: "Dolci e colazione", caloriesPer100g: 450, proteinPer100g: 7, carbsPer100g: 68, fatPer100g: 17, defaultPortionGrams: 30, aliases: ["cookies", "cookie", "biscuits", "biscuit"]),
        .init(id: "mela", name: "Mela", category: "Frutta e verdure", caloriesPer100g: 52, proteinPer100g: 0.3, carbsPer100g: 14, fatPer100g: 0.2, defaultPortionGrams: 180, aliases: ["granny smith", "apple"]),
        .init(id: "banana", name: "Banana", category: "Frutta e verdure", caloriesPer100g: 89, proteinPer100g: 1.1, carbsPer100g: 23, fatPer100g: 0.3, defaultPortionGrams: 120, aliases: ["banana"]),
        .init(id: "arancia", name: "Arancia", category: "Frutta e verdure", caloriesPer100g: 47, proteinPer100g: 0.9, carbsPer100g: 12, fatPer100g: 0.1, defaultPortionGrams: 180, aliases: ["orange"]),
        .init(id: "fragole", name: "Fragole", category: "Frutta e verdure", caloriesPer100g: 32, proteinPer100g: 0.7, carbsPer100g: 7.7, fatPer100g: 0.3, defaultPortionGrams: 150, aliases: ["strawberries", "strawberry"]),
        .init(id: "uva", name: "Uva", category: "Frutta e verdure", caloriesPer100g: 69, proteinPer100g: 0.7, carbsPer100g: 18, fatPer100g: 0.2, defaultPortionGrams: 150, aliases: ["bunch of grapes", "grapes", "grape"]),
        .init(id: "anguria", name: "Anguria", category: "Frutta e verdure", caloriesPer100g: 30, proteinPer100g: 0.6, carbsPer100g: 7.6, fatPer100g: 0.2, defaultPortionGrams: 300, aliases: ["watermelon"]),
        .init(id: "ananas", name: "Ananas", category: "Frutta e verdure", caloriesPer100g: 50, proteinPer100g: 0.5, carbsPer100g: 13, fatPer100g: 0.1, defaultPortionGrams: 150, aliases: ["pineapple"]),
        .init(id: "kiwi", name: "Kiwi", category: "Frutta e verdure", caloriesPer100g: 61, proteinPer100g: 1.1, carbsPer100g: 15, fatPer100g: 0.5, defaultPortionGrams: 100, aliases: ["kiwifruit", "kiwi"]),
        .init(id: "frutti_bosco", name: "Frutti di bosco", category: "Frutta e verdure", caloriesPer100g: 45, proteinPer100g: 1, carbsPer100g: 9, fatPer100g: 0.4, defaultPortionGrams: 100, aliases: ["blueberries", "raspberries", "blackberries", "berries"]),
        .init(id: "avocado", name: "Avocado", category: "Frutta e verdure", caloriesPer100g: 160, proteinPer100g: 2, carbsPer100g: 9, fatPer100g: 15, defaultPortionGrams: 100, aliases: ["avocado"]),
        .init(id: "verdure_grigliate", name: "Verdure grigliate", category: "Frutta e verdure", caloriesPer100g: 70, proteinPer100g: 2, carbsPer100g: 6, fatPer100g: 4, defaultPortionGrams: 200, aliases: ["grilled vegetables", "roasted vegetables", "mixed vegetables"]),
        .init(id: "broccoli", name: "Broccoli", category: "Frutta e verdure", caloriesPer100g: 35, proteinPer100g: 2.8, carbsPer100g: 7, fatPer100g: 0.4, defaultPortionGrams: 200, aliases: ["broccoli"]),
        .init(id: "patate_forno", name: "Patate al forno", category: "Frutta e verdure", caloriesPer100g: 120, proteinPer100g: 2.5, carbsPer100g: 22, fatPer100g: 3.5, defaultPortionGrams: 200, aliases: ["baked potato", "roasted potatoes", "potato wedges", "potatoes", "potato"]),
        .init(id: "riso_bianco", name: "Riso bianco", category: "Frutta e verdure", caloriesPer100g: 130, proteinPer100g: 2.7, carbsPer100g: 28, fatPer100g: 0.3, defaultPortionGrams: 200, aliases: ["steamed rice", "white rice", "rice bowl", "rice"]),
        .init(id: "couscous", name: "Cous cous", category: "Frutta e verdure", caloriesPer100g: 110, proteinPer100g: 4, carbsPer100g: 23, fatPer100g: 0.5, defaultPortionGrams: 200, aliases: ["couscous"]),
        .init(id: "insalata_riso", name: "Insalata di riso", category: "Frutta e verdure", caloriesPer100g: 160, proteinPer100g: 5, carbsPer100g: 24, fatPer100g: 5, defaultPortionGrams: 250, aliases: ["rice salad"]),
        .init(id: "torrone", name: "Torrone", category: "Dolci e colazione", caloriesPer100g: 450, proteinPer100g: 10, carbsPer100g: 52, fatPer100g: 21, defaultPortionGrams: 30, aliases: ["torrone", "nougat"]),
        .init(id: "focaccia", name: "Focaccia", category: "Pane e lievitati", caloriesPer100g: 290, proteinPer100g: 8, carbsPer100g: 40, fatPer100g: 11, defaultPortionGrams: 100, aliases: ["focaccia"]),
        .init(id: "piadina", name: "Piadina", category: "Pane e lievitati", caloriesPer100g: 320, proteinPer100g: 14, carbsPer100g: 34, fatPer100g: 14, defaultPortionGrams: 180, aliases: ["piadina", "wrap sandwich", "wrap"]),
        .init(id: "bretzel", name: "Bretzel", category: "Pane e lievitati", caloriesPer100g: 340, proteinPer100g: 10, carbsPer100g: 68, fatPer100g: 3, defaultPortionGrams: 100, aliases: ["pretzel", "bretzel"]),
        .init(id: "panettone", name: "Panettone", category: "Dolci e colazione", caloriesPer100g: 330, proteinPer100g: 6, carbsPer100g: 58, fatPer100g: 9, defaultPortionGrams: 80, aliases: ["panettone"]),
        .init(id: "pandoro", name: "Pandoro", category: "Dolci e colazione", caloriesPer100g: 380, proteinPer100g: 6, carbsPer100g: 52, fatPer100g: 17, defaultPortionGrams: 80, aliases: ["pandoro"]),
        .init(id: "cereali", name: "Cereali con latte", category: "Dolci e colazione", caloriesPer100g: 90, proteinPer100g: 4.5, carbsPer100g: 13.5, fatPer100g: 2.6, defaultPortionGrams: 250, aliases: ["cereal with milk", "breakfast cereal", "cereal"]),
        .init(id: "polenta", name: "Polenta", category: "Primi e piatti", caloriesPer100g: 100, proteinPer100g: 2, carbsPer100g: 21, fatPer100g: 0.5, defaultPortionGrams: 250, aliases: ["polenta", "cornmeal"]),
        .init(id: "arancini", name: "Arancini", category: "Primi e piatti", caloriesPer100g: 230, proteinPer100g: 6, carbsPer100g: 28, fatPer100g: 10, defaultPortionGrams: 150, aliases: ["arancini", "rice balls", "suppli"]),
        .init(id: "minestrone", name: "Minestrone", category: "Primi e piatti", caloriesPer100g: 55, proteinPer100g: 2.5, carbsPer100g: 8, fatPer100g: 1.5, defaultPortionGrams: 350, aliases: ["minestrone", "vegetable soup", "soup"]),
        .init(id: "paella", name: "Paella", category: "Fast food e internazionali", caloriesPer100g: 160, proteinPer100g: 9, carbsPer100g: 20, fatPer100g: 4.5, defaultPortionGrams: 350, aliases: ["paella"]),
        .init(id: "pollo_fritto", name: "Pollo fritto", category: "Fast food e internazionali", caloriesPer100g: 260, proteinPer100g: 22, carbsPer100g: 12, fatPer100g: 14, defaultPortionGrams: 200, aliases: ["fried chicken", "chicken wings"]),
        .init(id: "poke_bowl", name: "Poke bowl", category: "Fast food e internazionali", caloriesPer100g: 140, proteinPer100g: 9, carbsPer100g: 18, fatPer100g: 3, defaultPortionGrams: 350, aliases: ["poke bowl", "poke"]),
        .init(id: "aglio_olio", name: "Spaghetti aglio, olio e peperoncino", category: "Primi e piatti", caloriesPer100g: 170, proteinPer100g: 5, carbsPer100g: 28, fatPer100g: 5, defaultPortionGrams: 300, aliases: ["spaghetti aglio e olio", "garlic pasta"]),
        .init(id: "vongole", name: "Spaghetti alle vongole", category: "Primi e piatti", caloriesPer100g: 160, proteinPer100g: 9, carbsPer100g: 24, fatPer100g: 4, defaultPortionGrams: 300, aliases: ["spaghetti alle vongole", "linguine with clams", "clam pasta"]),
        .init(id: "pasta_panna_salmone", name: "Pasta panna e salmone", category: "Primi e piatti", caloriesPer100g: 200, proteinPer100g: 10, carbsPer100g: 22, fatPer100g: 8, defaultPortionGrams: 300, aliases: ["creamy salmon pasta", "salmon pasta"]),
        .init(id: "crostata", name: "Crostata", category: "Dolci e colazione", caloriesPer100g: 350, proteinPer100g: 5, carbsPer100g: 55, fatPer100g: 12, defaultPortionGrams: 100, aliases: ["fruit tart", "jam tart", "crostata", "tart"]),
        .init(id: "salame", name: "Salame", category: "Secondi e proteine", caloriesPer100g: 400, proteinPer100g: 26, carbsPer100g: 1, fatPer100g: 32, defaultPortionGrams: 60, aliases: ["salami"]),
        .init(id: "mortadella", name: "Mortadella", category: "Secondi e proteine", caloriesPer100g: 300, proteinPer100g: 16, carbsPer100g: 2, fatPer100g: 25, defaultPortionGrams: 60, aliases: ["mortadella", "bologna sausage"]),
        // Supplemento iOS: alimenti comuni assenti dall'archivio web, per non
        // perdere coperture che la vecchia classificazione generica aveva.
        .init(id: "melanzana", name: "Melanzana", category: "Frutta e verdure", caloriesPer100g: 25, proteinPer100g: 1, carbsPer100g: 6, fatPer100g: 0.2, defaultPortionGrams: 200, aliases: ["eggplant", "aubergine"]),
        .init(id: "zucchine", name: "Zucchine", category: "Frutta e verdure", caloriesPer100g: 17, proteinPer100g: 1.2, carbsPer100g: 3.1, fatPer100g: 0.3, defaultPortionGrams: 200, aliases: ["zucchini", "courgette"]),
        .init(id: "peperoni", name: "Peperoni", category: "Frutta e verdure", caloriesPer100g: 31, proteinPer100g: 1, carbsPer100g: 6, fatPer100g: 0.3, defaultPortionGrams: 150, aliases: ["bell pepper", "bell peppers", "pepper"]),
        .init(id: "pomodori", name: "Pomodori", category: "Frutta e verdure", caloriesPer100g: 18, proteinPer100g: 0.9, carbsPer100g: 3.9, fatPer100g: 0.2, defaultPortionGrams: 150, aliases: ["tomatoes", "tomato"]),
        .init(id: "carote", name: "Carote", category: "Frutta e verdure", caloriesPer100g: 41, proteinPer100g: 0.9, carbsPer100g: 10, fatPer100g: 0.2, defaultPortionGrams: 120, aliases: ["carrots", "carrot"]),
        .init(id: "cetriolo", name: "Cetriolo", category: "Frutta e verdure", caloriesPer100g: 15, proteinPer100g: 0.7, carbsPer100g: 3.6, fatPer100g: 0.1, defaultPortionGrams: 150, aliases: ["cucumber"]),
        .init(id: "funghi", name: "Funghi", category: "Frutta e verdure", caloriesPer100g: 22, proteinPer100g: 3.1, carbsPer100g: 3.3, fatPer100g: 0.3, defaultPortionGrams: 150, aliases: ["mushrooms", "mushroom"]),
        .init(id: "mais", name: "Mais", category: "Frutta e verdure", caloriesPer100g: 96, proteinPer100g: 3.4, carbsPer100g: 21, fatPer100g: 1.5, defaultPortionGrams: 150, aliases: ["corn on the cob", "sweet corn", "corn"]),
        .init(id: "pesce_bianco", name: "Pesce bianco", category: "Secondi e proteine", caloriesPer100g: 105, proteinPer100g: 22, carbsPer100g: 0, fatPer100g: 1.5, defaultPortionGrams: 180, aliases: ["white fish", "cod", "sea bass", "fish fillet", "fish"]),
        .init(id: "tonno", name: "Tonno", category: "Secondi e proteine", caloriesPer100g: 144, proteinPer100g: 30, carbsPer100g: 0, fatPer100g: 1, defaultPortionGrams: 120, aliases: ["tuna steak", "tuna"]),
        .init(id: "gamberi", name: "Gamberi", category: "Secondi e proteine", caloriesPer100g: 99, proteinPer100g: 24, carbsPer100g: 0.2, fatPer100g: 0.3, defaultPortionGrams: 150, aliases: ["shrimp", "prawns", "prawn"]),
        .init(id: "maiale", name: "Maiale", category: "Secondi e proteine", caloriesPer100g: 242, proteinPer100g: 27, carbsPer100g: 0, fatPer100g: 14, defaultPortionGrams: 180, aliases: ["pork chop", "pork"]),
        .init(id: "formaggio", name: "Formaggio", category: "Secondi e proteine", caloriesPer100g: 350, proteinPer100g: 25, carbsPer100g: 1.3, fatPer100g: 27, defaultPortionGrams: 50, aliases: ["cheese plate", "cheese"]),
        .init(id: "ricotta", name: "Ricotta", category: "Secondi e proteine", caloriesPer100g: 174, proteinPer100g: 11, carbsPer100g: 3, fatPer100g: 13, defaultPortionGrams: 100, aliases: ["ricotta"]),
        .init(id: "avena", name: "Porridge d'avena", category: "Dolci e colazione", caloriesPer100g: 110, proteinPer100g: 4, carbsPer100g: 18, fatPer100g: 2.5, defaultPortionGrams: 250, aliases: ["oatmeal", "porridge", "oats"]),
        .init(id: "muesli", name: "Muesli con latte/yogurt", category: "Dolci e colazione", caloriesPer100g: 180, proteinPer100g: 6, carbsPer100g: 27, fatPer100g: 5, defaultPortionGrams: 200, aliases: ["muesli", "granola"]),
        .init(id: "frutta_secca", name: "Frutta secca", category: "Dolci e colazione", caloriesPer100g: 600, proteinPer100g: 18, carbsPer100g: 20, fatPer100g: 50, defaultPortionGrams: 30, aliases: ["almonds", "walnuts", "peanuts", "hazelnuts", "cashews", "nuts", "almond", "walnut", "peanut"]),
        .init(id: "pera", name: "Pera", category: "Frutta e verdure", caloriesPer100g: 57, proteinPer100g: 0.4, carbsPer100g: 15, fatPer100g: 0.1, defaultPortionGrams: 170, aliases: ["pear"]),
        .init(id: "pesca", name: "Pesca", category: "Frutta e verdure", caloriesPer100g: 39, proteinPer100g: 0.9, carbsPer100g: 10, fatPer100g: 0.3, defaultPortionGrams: 150, aliases: ["peach"]),
        .init(id: "ciliegie", name: "Ciliegie", category: "Frutta e verdure", caloriesPer100g: 63, proteinPer100g: 1.1, carbsPer100g: 16, fatPer100g: 0.2, defaultPortionGrams: 150, aliases: ["cherries", "cherry"]),
        .init(id: "mango", name: "Mango", category: "Frutta e verdure", caloriesPer100g: 60, proteinPer100g: 0.8, carbsPer100g: 15, fatPer100g: 0.4, defaultPortionGrams: 180, aliases: ["mango"]),
        .init(id: "melone", name: "Melone", category: "Frutta e verdure", caloriesPer100g: 34, proteinPer100g: 0.8, carbsPer100g: 8, fatPer100g: 0.2, defaultPortionGrams: 250, aliases: ["cantaloupe", "melon"]),
        .init(id: "pancake", name: "Pancake", category: "Dolci e colazione", caloriesPer100g: 291, proteinPer100g: 6, carbsPer100g: 43, fatPer100g: 10, defaultPortionGrams: 150, aliases: ["pancakes", "pancake"]),
        .init(id: "waffle", name: "Waffle", category: "Dolci e colazione", caloriesPer100g: 291, proteinPer100g: 8, carbsPer100g: 33, fatPer100g: 14, defaultPortionGrams: 120, aliases: ["waffles", "waffle"]),
        .init(id: "ciambella", name: "Ciambella", category: "Dolci e colazione", caloriesPer100g: 452, proteinPer100g: 5, carbsPer100g: 51, fatPer100g: 25, defaultPortionGrams: 70, aliases: ["doughnut", "donut", "donuts"]),
        .init(id: "popcorn", name: "Popcorn", category: "Dolci e colazione", caloriesPer100g: 387, proteinPer100g: 13, carbsPer100g: 78, fatPer100g: 4.5, defaultPortionGrams: 50, aliases: ["popcorn"]),
        .init(id: "taco_burrito", name: "Taco / burrito", category: "Fast food e internazionali", caloriesPer100g: 226, proteinPer100g: 9, carbsPer100g: 25, fatPer100g: 10, defaultPortionGrams: 250, aliases: ["breakfast burrito", "burrito", "tacos", "taco"]),
        .init(id: "pollo_curry", name: "Pollo al curry", category: "Fast food e internazionali", caloriesPer100g: 170, proteinPer100g: 16, carbsPer100g: 8, fatPer100g: 8, defaultPortionGrams: 300, aliases: ["chicken curry", "curry"]),

    ]
}
