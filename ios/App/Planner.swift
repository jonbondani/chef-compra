import SwiftUI
import VisionKit

struct AddFood: View {
  @Environment(Home.self) var h
  @Environment(\.dismiss) var dismiss
  @State var name = ""
  @State var unit = "kg"
  @State var reference = ""
  @State var scanning = false
  @State var code = ""
  @State var count = "1"
  init(initial: Food? = nil) {
    _name = State(initialValue: initial?.name ?? "")
    _unit = State(initialValue: initial?.unit ?? "kg")
    _count = State(initialValue: initial?.name == "Huevos" ? "6" : "1")
  }
  private var catalogFoods: [Food] {
    let foods = Set(h.book.history.map(\.food))
    return foods.filter { name.clean.isEmpty || $0.name.key.contains(name.key) }
      .sorted { $0.name < $1.name }
  }

  private var barcodeField: some View {
    HStack {
      TextField("Código de barras", text: $code).keyboardType(.numberPad)
      if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
        Button("Escanear", systemImage: "barcode.viewfinder") { scanning = true }
      }
    }.task(id: code) {
      reference = ""
      if let match = h.book.codes?[code] {
        name = match.name
        unit = match.unit
      } else if [8, 12, 13, 14].contains(code.count) {
        let rows = (try? await h.catalog()) ?? h.book.history
        guard !Task.isCancelled, let match = rows.first(where: { $0.ean == code }) else {
          return
        }
        reference = match.source
        name = match.name
        unit = match.unit
        if let pack = match.pack { count = qty(pack) }
      }
    }.sheet(isPresented: $scanning) {
      ScanCode { value in
        code = value
        scanning = false
      }
    }
  }

  var body: some View {
    NavigationStack {
      Form {
        barcodeField
        if !reference.isEmpty {
          small(reference)
        } else if !code.isEmpty && h.book.codes?[code] == nil {
          small("Primera lectura. Indica el producto para asociarlo a este código.")
        }
        TextField("Producto", text: $name)
        TextField("Cantidad", text: $count).keyboardType(.decimalPad)
        Picker("Unidad", selection: $unit) { ForEach(units, id: \.self) { Text($0) } }.pickerStyle(
          .segmented)
        Section("Catálogo") {
          ForEach(catalogFoods) { f in
            Button("\(f.name) · \(f.unit)") {
              name = f.name
              unit = f.unit
            }
          }
        }
      }.navigationTitle("Añadir producto").toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button("Añadir") {
            guard let n = count.number else { return }
            let f = Food(name: name.clean, unit: unit)
            if !code.isEmpty {
              var codes = h.book.codes ?? [:]
              codes[code] = f
              h.book.codes = codes
            }
            h.week.extras[f, default: 0] += n
            h.week.done.remove(f)
            h.week.pantry.remove(f)
            h.lookup(f, compare: true)
            dismiss()
          }.disabled(name.clean.isEmpty || count.number == nil)
        }
      }
    }
  }
}

struct Planner: View {
  @Environment(Home.self) var h
  let days = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"]
  var body: some View {
    List {
      Section {
        Dates()
        NavigationLink {
          Generate()
        } label: {
          Label("Generar menú por presupuesto", systemImage: "slider.horizontal.3")
        }
        NavigationLink {
          NewRecipe()
        } label: {
          Label("Crear receta", systemImage: "book.closed.fill")
        }
      } footer: {
        Text("Los ingredientes se suman a Mi compra al guardar cada plato.")
      }
      ForEach(days.indices, id: \.self) { i in
        Section(days[i] + " · " + label(day(h.start, i))) {
          MealSlots(base: 2 * i)
          MealSlots(base: 2 * i + 1)
        }
      }
    }.navigationTitle("Menú semanal")
  }
}

private struct MealSlots: View {
  @Environment(Home.self) var h
  let base: Int

  var body: some View {
    ForEach(h.week.slots(for: base), id: \.self) { slot in
      MealRow(slot: slot)
    }
    if h.week.meals[base] != nil {
      NavigationLink(base % 2 == 0 ? "+ Otra comida" : "+ Otra cena") {
        EditMeal(slot: h.week.nextSlot(base), meal: nil)
      }
    }
  }
}

private struct MealRow: View {
  @Environment(Home.self) var h
  let slot: Int
  var body: some View {
    let m = h.week.meals[slot]
    NavigationLink {
      EditMeal(slot: slot, meal: m)
    } label: {
      HStack {
        Image(systemName: slot % 2 == 0 ? "sun.max.fill" : "moon.fill").foregroundStyle(
          slot % 2 == 0 ? Color.orange : Color.indigo
        ).frame(width: 38, height: 38).background(
          (slot % 2 == 0 ? Color.orange : Color.indigo).opacity(0.12),
          in: RoundedRectangle(cornerRadius: 13))
        VStack(alignment: .leading) {
          small(slot % 2 == 0 ? "Comida" : "Cena")
          Text(m?.dish ?? "Elegir plato").font(.headline)
          if let name = m?.person {
            Label(name, systemImage: "person.fill").font(.caption).foregroundStyle(.tint)
          }
        }
        Spacer()
        if let m { Label(String(m.people), systemImage: "person.2").font(.caption) }
      }
    }
  }
}
struct EditMeal: View {
  @Environment(Home.self) var h
  @Environment(\.dismiss) var dismiss
  let slot: Int
  @State var person: String
  @State var dish: String
  @State var people: Int
  init(slot: Int, meal: Meal?) {
    self.slot = slot
    _person = State(initialValue: meal?.person ?? "")
    _dish = State(initialValue: meal?.dish ?? "Arroz con pollo")
    _people = State(initialValue: meal?.people ?? 2)
  }
  var body: some View {
    let choices = h.book.dishes(for: h.week.meals[slot])
    let recipe: Basket = choices[dish] ?? [:]
    Form {
      Picker("Plato", selection: $dish) {
        ForEach(choices.keys.sorted(), id: \.self) { Text($0) }
      }
      Stepper("Personas · \(people)", value: $people, in: 1...30)
      TextField("Para quién · vacío para todos", text: $person)
      small("Por ración · " + nutritionLabel(recipe))
      ingredientsSection(recipe)
      Button("Guardar y actualizar compra") { save(recipe) }
      if h.week.meals[slot] != nil {
        Button("Quitar plato", role: .destructive) {
          h.week.plan(slot, nil)
          dismiss()
        }
      }
    }.navigationTitle(slot % 2 == 0 ? "Comida" : "Cena")
  }

  private func ingredientsSection(_ recipe: Basket) -> some View {
    let foods = recipe.keys.sorted { $0.name < $1.name }
    return Section("Ingredientes para \(people)") {
      ForEach(foods) { food in
        let amount = (recipe[food] ?? 0) * Double(people)
        LabeledContent(food.name, value: qty(amount) + " " + food.unit)
      }
    }
  }

  private func save(_ recipe: Basket) {
    let meal = Meal(
      dish: dish, people: people, ingredients: recipe,
      person: person.clean.isEmpty ? nil : person.clean)
    h.week.plan(slot, meal)
    for food in recipe.keys { h.lookup(food) }
    dismiss()
  }
}
