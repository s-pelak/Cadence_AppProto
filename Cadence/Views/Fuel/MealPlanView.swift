// MealPlanView.swift
//
// Meal Plan: EXACTLY two themes per week, always, from the locked
// alphabetical lists. Batch cooking, not a different meal each day: the week
// is built from 2–3 big batches cooked once on "prep day" (never "Sunday
// cook"), then repeated / leftover / remixed across the week.
//
// - One protein per week by default, two dishes max from that one batch.
//   Two proteins only when there is no common theme/protein across the
//   user's favourites — and the user can change it here.
// - Favourites extract THEMES, not literal dishes: the first week is built
//   from those themes; the third theme rotates in the following week.
// - "Cooking for N" scales recipes and the shopping list. Organic toggle is
//   off by default. Recipes meet macros approximately ("get them close") and
//   calories are labelled as an estimate only.
//
// Eastern European covers Polish/Hungarian food — there is no separate
// Polish/Hungarian theme, and no personal/personalised theme entries.

import SwiftUI

/// The locked theme lists, alphabetical. Cuisines first, then style/method.
enum FuelMealTheme: String, CaseIterable {
    // Cuisines.
    case americanComfort = "American / Comfort"
    case eastAsian = "East Asian"
    case easternEuropean = "Eastern European"
    case french = "French"
    case indianSouthAsian = "Indian / South Asian"
    case italian = "Italian"
    case mediterranean = "Mediterranean"
    case mexican = "Mexican"
    case middleEastern = "Middle Eastern"
    case spanish = "Spanish"
    case westernEuropean = "Western European"
    // Style / method.
    case airFryer = "Air fryer"
    case bbqGrill = "BBQ / grill"
    case curry = "Curry"
    case fish = "Fish"
    case meatless = "Meatless / plant-based"
    case onePot = "One-pot"
    case pasta = "Pasta"
    case roast = "Roast"
    case sheetPan = "Sheet pan"
    case slowCooker = "Slow cooker"
    case soupStew = "Soup & stew"
    case stirFry = "Stir-fry"
    case tacoBowl = "Taco / burrito bowl"

    static var cuisines: [FuelMealTheme] {
        [.americanComfort, .eastAsian, .easternEuropean, .french, .indianSouthAsian,
         .italian, .mediterranean, .mexican, .middleEastern, .spanish, .westernEuropean]
    }
    static var methods: [FuelMealTheme] {
        [.airFryer, .bbqGrill, .curry, .fish, .meatless, .onePot, .pasta, .roast,
         .sheetPan, .slowCooker, .soupStew, .stirFry, .tacoBowl]
    }
}

enum FuelWeekday: String, CaseIterable {
    case monday = "Monday"
    case tuesday = "Tuesday"
    case wednesday = "Wednesday"
    case thursday = "Thursday"
    case friday = "Friday"
    case saturday = "Saturday"
    case sunday = "Sunday"
}

struct FuelIngredient: Identifiable {
    let id = UUID()
    var name: String
    var quantity: Double
    var unit: String

    func scaled(by factor: Double) -> FuelIngredient {
        FuelIngredient(name: name, quantity: quantity * factor, unit: unit)
    }
}

struct FuelRecipe: Identifiable {
    let id = UUID()
    var name: String
    var theme: FuelMealTheme
    var protein: String
    /// Servings the quantities below are written for.
    var baseServings: Int
    var ingredients: [FuelIngredient]
    var proteinGramsPerServing: Double?
    var carbsGramsPerServing: Double?
}

struct FuelPlanDay: Identifiable {
    let id = UUID()
    var weekday: FuelWeekday
    var breakfast: String
    var lunch: String
    var dinner: String
}

struct FuelMealPlanWeek {
    var theme1: FuelMealTheme
    var theme2: FuelMealTheme
    var proteins: [String]
    var prepDay: FuelWeekday?
    var cookingFor: Int
    var organic: Bool
    var recipes: [FuelRecipe]
    var days: [FuelPlanDay]
}

/// Suggests themes from favourite dishes by keyword. A suggestion only —
// the user picks the week's two themes; nothing is cooked literally.
enum FuelThemeSuggester {
    private static let keywords: [(keyword: String, theme: FuelMealTheme)] = [
        ("taco", .mexican), ("burrito", .mexican), ("sushi", .eastAsian),
        ("pad thai", .eastAsian), ("ramen", .eastAsian), ("kimchi", .eastAsian),
        ("butter chicken", .indianSouthAsian), ("curry", .curry),
        ("tikka", .indianSouthAsian), ("pasta", .italian), ("spaghetti", .italian),
        ("pizza", .italian), ("shawarma", .middleEastern), ("hummus", .middleEastern),
        ("goulash", .easternEuropean), ("paprikash", .easternEuropean),
        ("pierogi", .easternEuropean), ("soup", .soupStew), ("stew", .soupStew),
        ("roast", .roast), ("bbq", .bbqGrill), ("stir", .stirFry),
        ("salmon", .fish), ("fish", .fish),
    ]

    static func themes(from favourites: [String]) -> [FuelMealTheme] {
        var found: [FuelMealTheme] = []
        for favourite in favourites {
            let lower = favourite.lowercased()
            for entry in keywords where lower.contains(entry.keyword) {
                if !found.contains(entry.theme) { found.append(entry.theme) }
            }
        }
        return found
    }
}

struct MealPlanView: View {
    var onSavePlan: (FuelMealPlanWeek) -> Void = { _ in }

    @State private var theme1: FuelMealTheme = .mexican
    @State private var theme2: FuelMealTheme = .eastAsian
    @State private var protein: String = ""
    @State private var useTwoProteins: Bool = false
    @State private var protein2: String = ""
    @State private var prepDay: FuelWeekday? = nil
    @State private var cookingFor: Int = 1
    @State private var organic: Bool = false
    @State private var favourites: [String] = []
    @State private var newFavourite = ""
    @State private var showingEditDay: FuelPlanDay? = nil
    /// Per-day edits the user made, kept across recomputation of the week.
    @State private var dayOverrides: [FuelWeekday: FuelPlanDay] = [:]

    private var proteins: [String] {
        let first = protein.trimmingCharacters(in: .whitespaces)
        var list = first.isEmpty ? [] : [first]
        if useTwoProteins {
            let second = protein2.trimmingCharacters(in: .whitespaces)
            if !second.isEmpty { list.append(second) }
        }
        return list
    }

    private var suggestedThemes: [FuelMealTheme] { FuelThemeSuggester.themes(from: favourites) }

    /// Two dishes max from the one batch (two batches only with two proteins).
    private var recipes: [FuelRecipe] {
        guard let mainProtein = proteins.first else { return [] }
        let batch1 = FuelRecipe(
            name: "\(theme1.rawValue) \(mainProtein) batch",
            theme: theme1, protein: mainProtein, baseServings: 4,
            ingredients: [
                FuelIngredient(name: mainProtein, quantity: 2.5, unit: "lb"),
                FuelIngredient(name: "Rice", quantity: 2, unit: "cups"),
                FuelIngredient(name: "Mixed vegetables", quantity: 4, unit: "cups"),
            ],
            proteinGramsPerServing: nil, carbsGramsPerServing: nil)
        var list = [batch1]
        if proteins.count > 1 {
            list.append(FuelRecipe(
                name: "\(theme2.rawValue) \(proteins[1]) batch",
                theme: theme2, protein: proteins[1], baseServings: 4,
                ingredients: [
                    FuelIngredient(name: proteins[1], quantity: 2.5, unit: "lb"),
                    FuelIngredient(name: "Rice", quantity: 2, unit: "cups"),
                    FuelIngredient(name: "Mixed vegetables", quantity: 4, unit: "cups"),
                ],
                proteinGramsPerServing: nil, carbsGramsPerServing: nil))
        } else {
            list.append(FuelRecipe(
                name: "\(theme2.rawValue) \(mainProtein) remix",
                theme: theme2, protein: mainProtein, baseServings: 4,
                ingredients: [
                    FuelIngredient(name: mainProtein, quantity: 1.5, unit: "lb"),
                    FuelIngredient(name: "Greens", quantity: 4, unit: "cups"),
                    FuelIngredient(name: "Flatbread or wraps", quantity: 4, unit: "pcs"),
                ],
                proteinGramsPerServing: nil, carbsGramsPerServing: nil))
        }
        return list
    }

    /// Days repeat / remix the batches — never seven different dishes.
    /// User edits to a day are kept in dayOverrides and win over the template.
    private var days: [FuelPlanDay] {
        let dish1 = recipes.first?.name ?? "Batch 1"
        let dish2 = recipes.count > 1 ? recipes[1].name : dish1
        return FuelWeekday.allCases.map { weekday in
            if let override = dayOverrides[weekday] { return override }
            return FuelPlanDay(
                weekday: weekday,
                breakfast: "Breakfast anchor",
                lunch: weekday == prepDay ? "Prep day — cook \(dish1)" : "Leftover \(dish1)",
                dinner: weekday == prepDay ? "\(dish2) — first serving" : "Remix \(dish2)")
        }
    }

    private var shoppingList: [FuelIngredient] {
        let factor = Double(cookingFor) / 4.0
        var merged: [String: FuelIngredient] = [:]
        for recipe in recipes {
            for ingredient in recipe.ingredients {
                let scaled = ingredient.scaled(by: factor)
                if var existing = merged[scaled.name] {
                    existing.quantity += scaled.quantity
                    merged[scaled.name] = existing
                } else {
                    merged[scaled.name] = scaled
                }
            }
        }
        return merged.values.sorted { $0.name < $1.name }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Exactly two themes, always.
                VStack(alignment: .leading, spacing: 8) {
                    Text("This week's themes — exactly two").font(.headline)
                    Picker("Theme 1", selection: $theme1) {
                        ForEach(FuelMealTheme.allCases, id: \.self) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    }
                    .onChange(of: theme1) { _, newTheme in
                        if theme2 == newTheme {
                            theme2 = FuelMealTheme.allCases.first { $0 != newTheme } ?? .eastAsian
                        }
                    }
                    Picker("Theme 2", selection: $theme2) {
                        ForEach(FuelMealTheme.allCases.filter { $0 != theme1 }, id: \.self) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    }
                    if theme1 == theme2 {
                        Text("The two themes must be different.").font(.caption).foregroundStyle(.orange)
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal)

                // Favourites -> themes, not literal dishes.
                VStack(alignment: .leading, spacing: 8) {
                    Text("Meals you love — we take the themes").font(.headline)
                    HStack {
                        TextField("Add a favourite meal", text: $newFavourite)
                        Button("Add") {
                            let value = newFavourite.trimmingCharacters(in: .whitespaces)
                            guard !value.isEmpty, !favourites.contains(value) else { return }
                            favourites.append(value)
                            newFavourite = ""
                        }
                        .buttonStyle(.bordered)
                    }
                    .textFieldStyle(.roundedBorder)
                    if !favourites.isEmpty {
                        FlowChips(items: favourites) { item in
                            favourites.removeAll { $0 == item }
                        }
                    }
                    if !suggestedThemes.isEmpty {
                        Text("Themes from your favourites: \(suggestedThemes.map(\.rawValue).joined(separator: ", ")). The first week uses two of these; the rest rotate in later.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal)

                // Protein rule + prep day + scaling controls, aligned.
                VStack(alignment: .leading, spacing: 8) {
                    Text("Batch cooking").font(.headline)
                    TextField("One protein for the week", text: $protein)
                        .textFieldStyle(.roundedBorder)
                    Toggle("Two proteins this week", isOn: $useTwoProteins)
                    if useTwoProteins {
                        TextField("Second protein", text: $protein2)
                            .textFieldStyle(.roundedBorder)
                        Text("Two proteins only when there is no common theme or protein across your favourites.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Two dishes max from the one batch. The week repeats and remixes the batches — it is not seven different dishes.")
                        .font(.caption).foregroundStyle(.secondary)
                    Picker("Prep day", selection: $prepDay) {
                        Text("Pick a day").tag(nil as FuelWeekday?)
                        ForEach(FuelWeekday.allCases, id: \.self) { day in
                            Text(day.rawValue).tag(day as FuelWeekday?)
                        }
                    }
                    Stepper("Cooking for \(cookingFor)", value: $cookingFor, in: 1...12)
                    Toggle("Organic produce", isOn: $organic)
                    Text("Recipes and the shopping list scale to Cooking for \(cookingFor). Organic is off by default.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding()
                .background(Color.gray.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal)

                // Prep day — its own clean card.
                if let prepDay {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Prep day — \(prepDay.rawValue)").font(.headline)
                        Text("Cook the batches once (about 90 minutes), then repeat and remix through the week.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        ForEach(recipes) { recipe in
                            Text("• \(recipe.name)").font(.subheadline)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.gray.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)
                }

                // Days: Breakfast / Lunch / Dinner rows, one per line.
                VStack(alignment: .leading, spacing: 8) {
                    Text("The week").font(.headline).padding(.horizontal)
                    ForEach(days) { day in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(day.weekday.rawValue).font(.headline)
                                Spacer()
                                Button("Edit day") { showingEditDay = day }
                                    .font(.subheadline)
                            }
                            Text("Breakfast — \(day.breakfast)").font(.subheadline)
                            Text("Lunch — \(day.lunch)").font(.subheadline)
                            Text("Dinner — \(day.dinner)").font(.subheadline)
                        }
                        .padding()
                        .background(Color.gray.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding(.horizontal)
                    }
                }

                // Recipes (scalable) + shopping list.
                VStack(alignment: .leading, spacing: 8) {
                    Text("Recipes — scaled for \(cookingFor)").font(.headline)
                    if recipes.isEmpty {
                        Text("Add the week's protein above to build the batches.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(recipes) { recipe in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(recipe.name).font(.subheadline).bold()
                            Text("Theme: \(recipe.theme.rawValue) · serves \(cookingFor)")
                                .font(.caption).foregroundStyle(.secondary)
                            ForEach(recipe.ingredients) { ingredient in
                                let scaled = ingredient.scaled(by: Double(cookingFor) / Double(recipe.baseServings))
                                Text("• \(scaled.name) — \(scaled.quantity, specifier: "%.1f") \(scaled.unit)")
                                    .font(.caption)
                            }
                            Text("Macros are approximate — get them close. Calories are an estimate only.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding()
                        .background(Color.gray.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    Text("Shopping list").font(.headline)
                    ForEach(shoppingList) { item in
                        Text("• \(item.name) — \(item.quantity, specifier: "%.1f") \(item.unit)\(organic ? " (organic)" : "")")
                            .font(.subheadline)
                    }
                }
                .padding(.horizontal)

                Button("Save this week") {
                    onSavePlan(FuelMealPlanWeek(
                        theme1: theme1, theme2: theme2, proteins: proteins,
                        prepDay: prepDay, cookingFor: cookingFor, organic: organic,
                        recipes: recipes, days: days))
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                .padding(.horizontal)
            }
            .padding(.vertical)
        }
        .sheet(item: $showingEditDay) { day in
            FuelEditDayView(day: day) { updated in
                dayOverrides[updated.weekday] = updated
                showingEditDay = nil
            }
        }
    }
}

/// Removable tap-to-add chips (never a comma-separated text field).
struct FlowChips: View {
    var items: [String]
    var onRemove: (String) -> Void = { _ in }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items, id: \.self) { item in
                    Button("\(item) ×") { onRemove(item) }
                        .buttonStyle(.bordered)
                }
            }
        }
    }
}

struct FuelEditDayView: View {
    @State var day: FuelPlanDay
    var onSave: (FuelPlanDay) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Breakfast", text: $day.breakfast)
                TextField("Lunch", text: $day.lunch)
                TextField("Dinner", text: $day.dinner)
            }
            .navigationTitle("Edit \(day.weekday.rawValue)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(day) }
                }
            }
        }
    }
}
