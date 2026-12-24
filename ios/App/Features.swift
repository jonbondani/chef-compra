import SwiftUI
import UserNotifications
import VisionKit

struct ScanCode: UIViewControllerRepresentable {
  let found: (String) -> Void
  class Delegate: NSObject, DataScannerViewControllerDelegate {
    let owner: ScanCode
    init(_ owner: ScanCode) { self.owner = owner }
    func dataScanner(
      _ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
      allItems: [RecognizedItem]
    ) {
      for case .barcode(let b) in addedItems {
        if let value = b.payloadStringValue {
          scanner.stopScanning()
          owner.found(value)
          return
        }
      }
    }
  }
  func makeCoordinator() -> Delegate { Delegate(self) }
  func makeUIViewController(context: Context) -> DataScannerViewController {
    let vc = DataScannerViewController(
      recognizedDataTypes: [.barcode(symbologies: [.ean8, .ean13, .upce, .code128])],
      isHighlightingEnabled: true)
    vc.delegate = context.coordinator
    return vc
  }
  func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
    try? vc.startScanning()
  }
}
struct NewRecipe: View {
  @Environment(Home.self) var h
  @Environment(\.dismiss) var dismiss
  @State var name = ""
  @State var food = ""
  @State var unit = "kg"
  @State var n = ""
  @State var contents = Basket()
  var body: some View {
    Form {
      TextField("Nombre del plato", text: $name)
      Section("Por persona") {
        TextField("Ingrediente", text: $food)
        TextField("Cantidad", text: $n).keyboardType(.decimalPad)
        Picker("Unidad", selection: $unit) { ForEach(units, id: \.self) { Text($0) } }
        Button("Añadir ingrediente") {
          guard let amount = n.number else { return }
          contents[Food(name: food.clean, unit: unit), default: 0] += amount
          n = ""
          food = ""
        }.disabled(n.number == nil || food.clean.isEmpty)
        ForEach(contents.keys.sorted { $0.name < $1.name }) { f in
          LabeledContent(f.name, value: qty(contents[f] ?? 0) + " " + f.unit).swipeActions {
            Button("Quitar", role: .destructive) { contents[f] = nil }
          }
        }
      }
      Button("Guardar receta") {
        var dishes = h.book.custom ?? [:]
        dishes[name.clean] = contents
        h.book.custom = dishes
        dismiss()
      }.disabled(
        contents.isEmpty || name.clean.isEmpty || h.book.dishes.keys.contains { $0.key == name.key }
      )
    }.navigationTitle("Nueva receta")
  }
}
struct Generate: View {
  @Environment(Home.self) var h
  @Environment(\.dismiss) var dismiss
  @State var people = 2
  @State var preferred = ""
  @State var excluded = ""
  @State var budget = "75"
  @State var plan: Week?
  @State var failed = false
  @State var prefs = Preferences()
  var body: some View {
    Form {
      TextField("Para quién · vacío para todos", text: $prefs.person)
      small("Se sustituye solo el menú de ese nombre. Las raciones se suman a la compra familiar.")
      Stepper("Personas · \(people)", value: $people, in: 1...30)
      LabeledContent("Presupuesto (€)") { TextField("75", text: $budget).keyboardType(.decimalPad) }
      TextField("Preferir, p. ej. pollo, pasta", text: $preferred)
      TextField("Excluir, p. ej. leche, queso", text: $excluded)
      small(
        "Se buscan palabras en los platos e ingredientes con precio. Revisa los alérgenos por separado."
      )
      Section("Por ración") {
        Picker("Proteínas", selection: $prefs.protein) {
          Text("Sin límite").tag("")
          Text("Media · 10 a <20 g").tag("medium")
          Text("Alta · ≥20 g").tag("high")
        }
        Toggle("Baja en grasas · ≤10 g", isOn: $prefs.lean)
        Toggle("Sin picante", isOn: $prefs.mild)
        Picker("Crema de verduras", selection: $prefs.cream) {
          Text("Sin añadir").tag("")
          ForEach(["Carrefour", "Dia", "Aldi"], id: \.self) { Text($0) }
        }
        if !prefs.cream.isEmpty {
          small("200 ml el martes y el viernes para cenar, con pollo o lentejas.")
        }
        small(
          "Sin límites se busca variedad. P proteínas · HC hidratos · G grasas. Estimación USDA con ingredientes declarados, pescado blanco para merluza y crema de Dia como referencia. El picante se filtra por nombre. Comprueba las etiquetas."
        )
      }
      Button("Proponer 14 platos") {
        plan = h.book.suggest(
          h.week, people: people, budget: Int((budget.number ?? 0) * 100), avoid: excluded,
          prefer: preferred, prefs: prefs)
        failed = plan == nil
      }
      if failed {
        Text("No encontré un menú completo. Revisa el presupuesto, los precios y los filtros.")
      }
      if let plan {
        Section("Compra estimada · " + money(Bill(plan, h.book, "").total)) {
          ForEach(0..<7, id: \.self) { i in
            VStack(alignment: .leading) {
              small(label(day(h.start, i)))
              ForEach(0..<2, id: \.self) { j in
                if let meal = plan.menu(prefs.person, 2 * i + j) {
                  Text(meal.dish)
                  small(nutritionLabel(meal.ingredients ?? [:]))
                }
              }
            }
          }
          Button("Guardar menú de " + (prefs.person.clean.isEmpty ? "todos" : prefs.person.clean)) {
            h.week = plan
            dismiss()
          }
        }
      }
    }.onChange(of: prefs) {
      plan = nil
      failed = false
    }.onChange(of: [budget, preferred, excluded, String(people)]) {
      plan = nil
      failed = false
    }.navigationTitle("Planificar semana")
  }
}

extension Home {
  func save(_ q: Quote) {
    if book.record(q) {
      message = "Ha bajado \(q.name) en \(q.store) a \(money(q.cents))/\(q.unit)."
    }
  }
  func remind(_ f: Food, _ date: Date?) {
    var values = book.expiry ?? [:]
    values[f] = date
    book.expiry = values
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [f.id])
    guard let date else { return }
    Task {
      do {
        guard try await center.requestAuthorization(options: [.alert, .sound]) else {
          message = "Activa las notificaciones para recibir avisos."
          return
        }
        let content = UNMutableNotificationContent()
        content.title = "Revisa " + f.name
        content.body = "Caduca el " + label(date)
        content.sound = .default
        let when = calendar.startOfDay(for: day(date, -1)).addingTimeInterval(9 * 3600)
        try await center.add(
          UNNotificationRequest(
            identifier: f.id, content: content,
            trigger: UNTimeIntervalNotificationTrigger(
              timeInterval: max(2, when.timeIntervalSinceNow), repeats: false)))
      } catch { message = "No se pudo programar el aviso." }
    }
  }
}
struct Expiration: View {
  @Environment(Home.self) var h
  let food: Food
  @State var date = day(Date(), 7)
  var body: some View {
    DisclosureGroup("Aviso de caducidad") {
      DatePicker("Caduca", selection: $date, in: Date()..., displayedComponents: .date)
      Button("Avisar el día anterior") { h.remind(food, date) }
      if let saved = h.book.expiry?[food] {
        Button("Quitar aviso del " + label(saved)) { h.remind(food, nil) }
      }
    }
  }
}
