import PhotosUI
import SwiftUI
import Vision

struct Catalog: View {
  @Environment(Home.self) var h
  @State var scan = false
  @State var search = ""
  @State var cp = ""
  var body: some View {
    List {
      Button("Ticket, foto o precio manual", systemImage: "camera.fill") { scan = true }
      Button("Actualizar precios") {
        for f in Set(h.book.history.map(\.food)).union(h.week.basket.keys) {
          h.lookup(f, compare: h.week.basket[f] != nil)
        }
      }
      small(h.catalogStatus)
      Toggle(
        "Incluir ofertas Lidl Plus",
        isOn: Binding(
          get: { h.book.lidlPlus == true },
          set: { value in
            h.book.lidlPlus = value
            h.reports.removeAll()
            for f in h.week.basket.keys { h.lookup(f, compare: true) }
          }))
      DisclosureGroup("Zona de búsqueda · " + h.postalCode) {
        TextField("Código postal", text: $cp).keyboardType(.numberPad).onAppear {
          cp = h.postalCode
        }
        Button("Guardar y actualizar lista") {
          h.postalCode = cp
          for f in h.week.basket.keys { h.lookup(f, compare: true) }
        }.disabled(
          cp.range(of: #"^(0[1-9]|[1-4][0-9]|5[0-2])[0-9]{3}$"#, options: .regularExpression) == nil
        )
        small(
          "Al consultar precios se envían el nombre, la unidad, el código postal y la preferencia de Lidl Plus. Carrefour usa su catálogo general. El historial conserva las zonas anteriores."
        )
      }
      ForEach((h.book.expiry ?? [:]).keys.sorted { $0.name < $1.name }) { f in
        if let date = h.book.expiry?[f] { Text(f.name + " · caduca " + label(date)) }
      }
      Section("Precios registrados") {
        ForEach(
          Set(h.book.history.map(\.food)).union(h.week.basket.keys).filter {
            search.isEmpty || $0.name.key.contains(search.key)
          }.sorted { $0.name < $1.name }
        ) { f in
          NavigationLink {
            History(food: f)
          } label: {
            HStack {
              if let pos = ["Leche", "Huevos", "Pan", "Arroz", "Tomate", "Pollo"].firstIndex(
                of: f.name)
              {
                FoodArt(position: pos)
              }
              Text(f.name)
              Spacer()
              if let p = h.book.prices(f).first {
                small("\(p.store) · \(money(p.cents))/\(f.unit)")
              }
            }
          }
        }
      }
    }.searchable(text: $search).navigationTitle("Precios").sheet(isPresented: $scan) { Record() }
  }
}

struct History: View {
  @Environment(Home.self) var h
  let food: Food
  @State var scan = false
  var body: some View {
    let prices = h.book.prices(food)
    List {
      Expiration(food: food)
      Button("Registrar precio", systemImage: "camera") { scan = true }
      Button("Actualizar precios", systemImage: "arrow.clockwise") {
        h.lookup(food, manual: true)
      }.disabled(h.busy.contains(food))
      if h.searching.contains(food) {
        ProgressView("Buscando en cinco supermercados…")
      } else if h.failed.contains(food) {
        small("No se pudo completar la búsqueda. Conservamos los precios anteriores.")
      } else if let report = h.reports[food] {
        Section("Última búsqueda") {
          ForEach(shops, id: \.self) { shop in
            LabeledContent(shop, value: SearchResult.description(report[shop]))
          }
        }
      }
      Section {
        ForEach(prices) { p in
          VStack(alignment: .leading, spacing: 4) {
            LabeledContent(p.store, value: money(p.cents) + "/" + food.unit).bold()
            small(p.source)
            small(
              label(p.date) + " · +" + money(p.cents - (prices.first?.cents ?? 0))
                + " frente al mínimo")
          }
        }
      } header: {
        Text("Último precio por comercio")
      } footer: {
        Text(
          "Las variedades, formatos y zonas pueden diferir. Verifica las referencias y desliza para borrar errores del historial."
        )
      }
      Section("Historial por " + food.unit) {
        ForEach(h.book.history.filter { $0.food == food }.sorted { $0.date > $1.date }) { p in
          VStack(alignment: .leading) {
            LabeledContent(p.store, value: money(p.cents))
            small(p.date.formatted(date: .abbreviated, time: .shortened) + " · " + p.source)
          }.swipeActions {
            Button("Borrar", role: .destructive) { h.book.history.removeAll { $0.id == p.id } }
          }
        }
      }
    }.navigationTitle(food.name).sheet(isPresented: $scan) { Record(food: food) }
  }
}

struct Camera: UIViewControllerRepresentable {
  let capture: (UIImage) -> Void
  class Delegate: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    let parent: Camera
    init(_ parent: Camera) { self.parent = parent }
    func imagePickerController(
      _ picker: UIImagePickerController,
      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      picker.dismiss(animated: true)
      if let image = info[.originalImage] as? UIImage { parent.capture(image) }
    }
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
      picker.dismiss(animated: true)
    }
  }
  func makeCoordinator() -> Delegate { Delegate(self) }
  func makeUIViewController(context: Context) -> UIImagePickerController {
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    picker.delegate = context.coordinator
    return picker
  }
  func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
}

func recognize(_ data: Data) async throws -> [String] {
  let request = VNRecognizeTextRequest()
  request.recognitionLanguages = ["es-ES", "en-US"]
  request.recognitionLevel = .accurate
  try VNImageRequestHandler(data: data).perform([request])
  return request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
}

struct Record: View {
  @Environment(Home.self) var h
  @Environment(\.dismiss) var dismiss
  @State var name: String
  @State var unit: String
  @State var store = ""
  @State var chosen = false
  @State var ticket: Ticket?
  @State var items = [TicketItem]()
  @State var result = ""
  @State var packaged = false
  @State var amount = "1"
  @State var price = ""
  @State var photo: PhotosPickerItem?
  @State var camera = false
  @State var lines = [String]()
  @State var status = ""
  @State var date = Date()
  init(food: Food? = nil) {
    _name = State(initialValue: food?.name ?? "")
    _unit = State(initialValue: food?.unit ?? "kg")
  }
  var cents: Int? {
    guard let a = amount.number, let p = price.number else { return nil }
    let n = (100 * p / a).rounded()
    return (1...10_000_000).contains(n) ? Int(n) : nil
  }
  func read(_ data: Data?) async {
    lines = []
    status = "Leyendo…"
    guard let data, let rows = try? await recognize(data), !rows.isEmpty else {
      status = "No se pudo leer. Prueba otra foto o escribe el precio."
      return
    }
    lines = rows
    result = ""
    let shop = detectShop(rows)
    let parsed = parseTicket(rows)
    ticket = parsed.items.isEmpty ? nil : parsed
    items = parsed.items.map { it in
      var it = it
      it.price = it.cents.map { String(format: "%.2f", Double($0) / 100) } ?? ""
      it.price = it.price.replacingOccurrences(of: ".", with: ",")
      it.on = (it.cents ?? 0) > 0
      return it
    }
    if let shop, !chosen { store = shop }
    status =
      (parsed.items.isEmpty
        ? "No se detectaron precios. Toca un texto o importe para rellenar la ficha."
        : "\(parsed.items.count) precios detectados. Revisa los marcados en naranja e importa.")
    if let shop, chosen, shop != store {
      status += " El ticket parece de \(shop); se mantiene \(store)."
    } else if shop == nil, !chosen {
      status += " No se reconoció el comercio: elígelo antes de guardar."
    }
  }
  var importable: [TicketItem] {
    items.compactMap { it in
      guard it.on, !it.name.clean.isEmpty, let p = it.price.number else { return nil }
      var it = it
      it.name = it.name.clean
      it.cents = Int((p * 100).rounded())
      return it
    }
  }
  func importTicket() {
    let picked = importable
    let sum = h.book.ticketSummary(picked, store)
    for it in picked {
      h.save(
        Quote(
          store: store, cents: it.cents!, source: "Usuario · ticket", date: date, name: it.name,
          unit: it.unit))
    }
    result = ticketReport(sum, imported: picked.count, of: items.count, store: store)
    items = []
    ticket = nil
  }
  var shopChoice: Binding<String> {
    Binding(
      get: { store },
      set: {
        store = $0
        chosen = true
      })
  }
  func select(_ row: String) {
    if let r = row.range(
      of: #"[0-9]+[.,][0-9]{2}(?![0-9])"#, options: [.regularExpression, .backwards])
    {
      price = String(row[r])
      if row[..<r.lowerBound].contains(where: { $0.isLetter }) {
        name = String(row[..<r.lowerBound]).clean
      }
    } else {
      name = row
    }
  }
  var body: some View {
    NavigationStack {
      Form {
        Section {
          PhotosPicker(selection: $photo, matching: .images) {
            Label("Elegir foto", systemImage: "photo")
          }
          if UIImagePickerController.isSourceTypeAvailable(.camera) {
            Button("Hacer foto", systemImage: "camera") { camera = true }
          }
          if !status.isEmpty { small(status) }
          if !result.isEmpty { Text(result).bold() }
        }
        if let ticket, !items.isEmpty {
          TicketSection(
            check: ticketCheck(ticket), items: $items, count: importable.count,
            disabled: store.isEmpty || importable.isEmpty, action: importTicket)
        }
        Section("Revisar precio") {
          Picker("Comercio", selection: shopChoice) {
            Text("Elige comercio").tag("")
            ForEach(shops, id: \.self) { Text($0).tag($0) }
          }
          DatePicker("Fecha", selection: $date, in: ...Date(), displayedComponents: .date)
          TextField("Producto", text: $name)
          Menu("Usar producto del catálogo") {
            ForEach(
              Set(h.book.history.map(\.food)).union(h.week.basket.keys).sorted { $0.name < $1.name }
            ) { f in
              Button(f.name + " · " + f.unit) {
                name = f.name
                unit = f.unit
              }
            }
          }
          Picker("Unidad", selection: $unit) { ForEach(units, id: \.self) { Text($0) } }
            .pickerStyle(.segmented)
          LabeledContent("Cantidad (\(unit))") {
            TextField("Ej. 0,5", text: $amount).keyboardType(.decimalPad).multilineTextAlignment(
              .trailing)
          }
          LabeledContent("Total (€)") {
            TextField("0,00", text: $price).keyboardType(.decimalPad).multilineTextAlignment(
              .trailing)
          }
          Toggle("Cantidad de un envase indivisible", isOn: $packaged)
          if let cents { Text(money(cents) + "/" + unit).bold() }
          Button("Guardar precio") {
            guard let cents else { return }
            h.save(
              Quote(
                store: store, cents: cents,
                source: lines.isEmpty ? "Usuario · manual" : "Usuario · foto",
                pack: packaged ? amount.number : nil, date: date,
                name: name.clean, unit: unit))
            if lines.isEmpty {
              dismiss()
            } else {
              status = "Guardado · \(name). Puedes elegir otra línea."
              name = ""
              price = ""
              amount = "1"
            }
          }.disabled(cents == nil || name.clean.isEmpty || store.isEmpty)
        }
        if !lines.isEmpty {
          Section("Texto detectado") {
            ForEach(lines.indices, id: \.self) { i in Button(lines[i]) { select(lines[i]) } }
          }
        }
      }.navigationTitle("Registrar precio").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Cerrar") { dismiss() } }
        .task(id: photo) {
          if let photo { await read(try? await photo.loadTransferable(type: Data.self)) }
        }
        .fullScreenCover(isPresented: $camera) {
          Camera { image in
            camera = false
            Task { await read(image.jpegData(compressionQuality: 0.9)) }
          }.ignoresSafeArea()
        }
    }
  }
}

struct TicketSection: View {
  let check: String
  @Binding var items: [TicketItem]
  let count: Int
  let disabled: Bool
  let action: () -> Void
  var body: some View {
    Section("Precios del ticket") {
      small(check)
      ForEach($items) { $it in TicketRow(item: $it) }
      Button("Importar \(count) precios", action: action).bold().disabled(disabled)
    }
  }
}

struct TicketRow: View {
  @Binding var item: TicketItem
  var doubtful: Bool { item.review || item.price.number == nil }
  var body: some View {
    HStack {
      Button {
        item.on.toggle()
      } label: {
        Image(systemName: item.on ? "checkmark.circle.fill" : "circle")
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Importar " + item.name)
      TextField("Producto", text: $item.name)
      TextField("€", text: $item.price)
        .keyboardType(.decimalPad)
        .multilineTextAlignment(.trailing)
        .frame(width: 70)
        .onChange(of: item.price) {
          if item.price.number != nil { item.on = true }
        }
      Text("/" + item.unit).foregroundStyle(.secondary)
    }
    .listRowBackground(doubtful ? Color.orange.opacity(0.18) : Color.clear)
  }
}

func ticketCheck(_ t: Ticket) -> String {
  guard let total = t.total else {
    return "No se leyó el total del ticket: revisa los importes antes de importar."
  }
  if t.matches { return "La suma leída coincide con el total del ticket (\(money(total)))." }
  let sum = money(t.sum)
  return "La suma leída (\(sum)) no coincide con el total del ticket (\(money(total))). Revisa los importes."
}
