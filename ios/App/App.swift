import SwiftUI

let green = Color(red: 0.03, green: 0.32, blue: 0.24)
func money(_ n: Int) -> String {
  (Double(n) / 100).formatted(.currency(code: "EUR").locale(Locale(identifier: "es_ES")))
}
func qty(_ n: Double) -> String {
  n.formatted(.number.precision(.fractionLength(0...3)).locale(Locale(identifier: "es_ES")))
}
func small(_ s: String) -> some View { Text(s).font(.subheadline).foregroundStyle(.secondary) }
let calendar = Calendar(identifier: .iso8601)
func day(_ start: Date, _ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: start)! }
func label(_ date: Date) -> String {
  date.formatted(.dateTime.locale(Locale(identifier: "es")).day().month(.abbreviated))
}

@MainActor @Observable final class Home {
  static let path = URL.documentsDirectory.appending(path: "Chef.json")
  var message = ""
  var damaged = false
  var family = UserDefaults.standard.string(forKey: "family") ?? "" {
    didSet {
      if oldValue != family { UserDefaults.standard.removeObject(forKey: "lastWeekSync") }
      UserDefaults.standard.set(family, forKey: "family")
    }
  }
  var syncing = false
  var privateCode = UserDefaults.standard.string(forKey: "privateCode") ?? "" {
    didSet {
      if oldValue != privateCode { UserDefaults.standard.removeObject(forKey: "lastProfileSync") }
      UserDefaults.standard.set(privateCode, forKey: "privateCode")
    }
  }
  var profileBusy = false
  var profileState = "Conectando…"
  var profileConflict: SharedProfile?
  var profileToken = ""
  var syncStatus = "Conectando…"
  var conflict: SharedWeek?
  var conflictKey = ""
  var forceUpload = false
  var book: Book {
    didSet {
      guard !damaged else {
        message = "Archivo dañado. Los cambios solo estarán disponibles durante esta sesión."
        return
      }
      do { try JSONEncoder().encode(book).write(to: Self.path, options: .atomic) } catch {
        message = "No se pudo guardar la compra."
      }
    }
  }
  var start = calendar.dateInterval(of: .weekOfYear, for: Date())!.start {
    didSet {
      conflict = nil
      forceUpload = false
    }
  }
  var key: String {
    let c = calendar.dateComponents([.year, .month, .day], from: start)
    return "\(c.year!)-\(c.month!)-\(c.day!)"
  }
  var week: Week {
    get { book.weeks[key] ?? Week() }
    set { book.weeks[key] = newValue }
  }
  var store = ""
  var busy = Set<Food>()
  init() {
    if FileManager.default.fileExists(atPath: Self.path.path) {
      do { book = try JSONDecoder().decode(Book.self, from: Data(contentsOf: Self.path)) } catch {
        book = Book()
        damaged = true
        message = "Error al leer la copia local. Revisa el archivo antes de editar."
      }
    } else {
      let url = Bundle.main.url(forResource: "Prices", withExtension: "json")!
      book = Book(
        history: (try? JSONDecoder().decode([Quote].self, from: Data(contentsOf: url))) ?? [])
    }
    if !damaged, let url = Bundle.main.url(forResource: "Prices", withExtension: "json"),
      let data = try? Data(contentsOf: url),
      let seed = try? JSONDecoder().decode([Quote].self, from: data)
    {
      for q in seed
      where q.name.hasPrefix("Crema de verduras ")
        && !book.history.contains(where: { $0.name == q.name })
      { book.history.append(q) }
    }
  }
  var fetching: Task<[Quote], Error>?
  var stale = Set<Food>()
  var catalogStatus = "Se conserva el último precio conocido"
  func catalog() async throws -> [Quote] {
    if let fetching { return try await fetching.value }
    let task = Task { () throws -> [Quote] in
      for host in [
        endpoint + "/prices.php",
        "https://raw.githubusercontent.com/jonbondani/chef-compra/catalog/prices.json",
      ] {
        do {
          let (data, response) = try await URLSession.shared.data(
            for: URLRequest(url: URL(string: host)!, timeoutInterval: 8))
          guard (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
          let rows = try JSONDecoder().decode([Quote].self, from: data)
          guard !rows.isEmpty else { continue }
          catalogStatus =
            host.hasPrefix(endpoint)
            ? "Catálogo · reclamatucomunidad.com" : "Catálogo de respaldo · GitHub"
          return rows
        } catch { continue }
      }
      catalogStatus = "Sin conexión · precios históricos"
      throw URLError(.cannotConnectToHost)
    }
    fetching = task
    defer { fetching = nil }
    return try await task.value
  }
  var reports = [Food: [String: String]]()
  var searching = Set<Food>()
  var failed = Set<Food>()
  var postalCode = UserDefaults.standard.string(forKey: "searchCP") ?? "28001" {
    didSet { UserDefaults.standard.set(postalCode, forKey: "searchCP") }
  }

  func livePrices(_ f: Food) async throws -> [Quote] {
    searching.insert(f)
    defer { searching.remove(f) }
    var request = URLRequest(url: URL(string: endpoint + "/search.php")!, timeoutInterval: 26)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let cp = postalCode
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "name": f.name, "unit": f.unit, "cp": cp, "lidlPlus": book.lidlPlus == true,
    ])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw URLError(.badServerResponse)
    }
    let result = try JSONDecoder().decode(SearchResult.self, from: data)
    reports[f] = result.status
    return result.prices.filter {
      $0.food == f && shops.contains($0.store) && (1...10_000_000).contains($0.cents)
    }.map { row in
      var quote = row
      switch result.status[row.store] {
      case "ok": quote.source += " · CP " + cp
      case "fallback": quote.source += " · Otra zona"
      default: break
      }
      return quote
    }
  }

  func lookup(_ f: Food, manual: Bool = false, compare: Bool = false) {

    guard busy.insert(f).inserted else { return }
    Task {
      defer { busy.remove(f) }
      do {

        reports[f] = nil
        failed.remove(f)
        var matches = ((try? await catalog()) ?? []).filter {
          $0.food == f && (1...10_000_000).contains($0.cents)
        }
        if matches.isEmpty || manual || compare {
          do {
            let live = try await livePrices(f)
            let seen = Set(live.map(\.store))
            matches = live + matches.filter { !seen.contains($0.store) }
            for row in matches where !seen.contains(row.store) {
              let blocked = reports[f]?[row.store] == "blocked"
              reports[f]?[row.store] = blocked ? "blocked_catalog" : "catalog"
            }
          } catch {
            if matches.isEmpty { throw error }
            failed.insert(f)
          }
        }
        if matches.isEmpty { stale.insert(f) } else { stale.remove(f) }
        if matches.isEmpty && manual {
          message = "Sin novedades. Conservamos el último precio conocido."
        }
        for m in matches {
          if let old = book.prices(f).first(where: { $0.store == m.store }), old.date >= m.date {
            continue
          }
          save(m)
        }
      } catch {
        failed.insert(f)
        stale.insert(f)
        if manual { message = "Catálogo no disponible. Conservamos el historial." }
      }
    }
  }
}

@main struct Chef: App {
  @Environment(\.scenePhase) var phase
  @State private var h = Home()
  var body: some Scene {
    WindowGroup {
      TabView {
        NavigationStack { Shopping() }.tabItem { Label("Compra", systemImage: "basket") }
        NavigationStack { Planner() }.tabItem { Label("Menú", systemImage: "calendar") }
        NavigationStack { Catalog() }.tabItem { Label("Precios", systemImage: "tag") }
      }.environment(h).environment(\.locale, Locale(identifier: "es_ES"))
        .task(id: phase) { if phase == .active { for f in h.week.basket.keys { h.lookup(f) } } }
        .task(id: h.privateCode + String(describing: phase)) {
          guard phase == .active, !h.privateCode.isEmpty else { return }
          while !Task.isCancelled {
            await h.syncProfile()
            try? await Task.sleep(for: .seconds(5))
          }
        }
        .task(id: h.family + h.key + String(describing: phase)) {
          guard phase == .active, !h.family.isEmpty else { return }
          while !Task.isCancelled {
            await h.sync()
            try? await Task.sleep(for: .seconds(5))
          }
        }
        .tint(
          Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .systemMint : UIColor(green) })
        )
        .alert(
          "Chef Compra",
          isPresented: Binding(get: { !h.message.isEmpty }, set: { _ in h.message = "" })
        ) {
          Button("Aceptar") {}
        } message: {
          Text(h.message)
        }
    }
  }
}
struct Dates: View {
  @Environment(Home.self) var h
  var body: some View {
    HStack {
      Button("Anterior", systemImage: "chevron.left") { h.start = day(h.start, -7) }.labelStyle(
        .iconOnly)
      Spacer()
      Button(label(h.start) + " – " + label(day(h.start, 6))) {
        h.start = calendar.dateInterval(of: .weekOfYear, for: Date())!.start
      }.font(.headline)
      Spacer()
      Button("Siguiente", systemImage: "chevron.right") { h.start = day(h.start, 7) }.labelStyle(
        .iconOnly)
    }.buttonStyle(.borderless)
  }
}
struct FoodArt: View {
  let position: Int
  var body: some View {
    Image("Foods").resizable().frame(width: 132, height: 132)
      .offset(x: CGFloat(1 - position % 3) * 44, y: position < 3 ? 28 : -32)
      .frame(width: 44, height: 44).clipped().accessibilityHidden(true)
  }
}
struct BasketSummary: View {
  @Environment(Home.self) var h
  @Environment(\.colorScheme) var scheme
  @Environment(\.dynamicTypeSize) var textSize
  let bill: Bill
  var dark: Bool { scheme == .dark }
  var body: some View {
    let active = Set(h.week.basket.keys).subtracting(h.week.pantry)
    let count = active.intersection(h.week.done).count
    VStack(spacing: 12) {
      HStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 8) {
          Text(bill.missing > 0 ? "Subtotal estimado" : "Total estimado").font(
            .subheadline.weight(.medium))
          Text(money(bill.total)).font(.system(size: 43, weight: .bold, design: .rounded))
            .minimumScaleFactor(0.55).lineLimit(1).contentTransition(.numericText())
          Menu {
            ForEach([""] + shops, id: \.self) { s in
              let b = Bill(h.week, h.book, s)
              Button(
                (s.isEmpty ? "Mejor combinación" : s) + " · " + money(b.total)
                  + (b.fallback.isEmpty ? "" : " estimado")
                  + (b.missing > 0 ? " (faltan \(b.missing))" : " (+\(money(b.extra)))")
              ) { h.store = s }
            }
          } label: {
            HStack(spacing: 5) {
              Text(h.store.isEmpty ? "Mejor combinación" : h.store)
              Image(systemName: "chevron.down").font(.caption2.bold())
            }
            .font(.subheadline.weight(.semibold)).padding(.horizontal, 11).padding(.vertical, 9)
            .background(.white.opacity(dark ? 0.13 : 0.72), in: Capsule())
          }.buttonStyle(.plain)
          if !h.store.isEmpty {
            Text("+\(money(bill.extra)) frente al mínimo comparable").font(.caption)
          }
          if bill.trips > 0 { Text("Incluye \(money(bill.trips)) en viajes").font(.caption) }
          if bill.missing > 0 { Text("\(bill.missing) sin precio").font(.caption.bold()) }
          if !bill.fallback.isEmpty {
            Text("\(bill.fallback.count) precios de otras tiendas").font(.caption)
          }
        }.frame(maxWidth: .infinity, alignment: .leading).layoutPriority(1)
        if !textSize.isAccessibilitySize {
          Image("BasketArt").resizable().scaledToFit().frame(maxWidth: 155, maxHeight: 148)
            .accessibilityHidden(true)
        }
      }
      if !active.isEmpty {
        HStack {
          ProgressView(value: Double(count), total: Double(active.count)).tint(dark ? .mint : green)
          Text("\(count) de \(active.count) en cesta").font(.caption.weight(.medium))
        }
      }
    }.padding(17).foregroundStyle(dark ? Color.white : Color(red: 0.025, green: 0.24, blue: 0.18))
      .background(
        LinearGradient(
          colors: dark
            ? [
              Color(red: 0.08, green: 0.22, blue: 0.18), Color(red: 0.12, green: 0.41, blue: 0.35),
            ]
            : [
              Color(red: 0.86, green: 0.97, blue: 0.92), Color(red: 0.58, green: 0.86, blue: 0.75),
            ], startPoint: .topLeading, endPoint: .bottomTrailing),
        in: RoundedRectangle(cornerRadius: 27, style: .continuous))
  }
}
struct InsightButton: View {
  let title: String
  let detail: String
  let symbol: String
  let color: Color
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(
            .white
          ).frame(width: 32, height: 32).background(
            color.gradient, in: RoundedRectangle(cornerRadius: 10))
          Spacer()
          Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
        }.padding(.bottom, 5)
        Text(title).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.85)
        Text(detail).font(.caption).foregroundStyle(.secondary)
      }.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
          Color(uiColor: .secondarySystemGroupedBackground),
          in: RoundedRectangle(cornerRadius: 21, style: .continuous))
    }.buttonStyle(.plain)
  }
}
struct PurchaseHome: View {
  @Environment(Home.self) var h
  @Environment(\.dynamicTypeSize) var textSize
  @Binding var add: Bool
  @Binding var ticket: Bool
  @Binding var quick: Food?
  @Binding var archive: Bool
  @Binding var analysis: Bool
  let bill: Bill
  let foods = ["Leche", "Huevos", "Pan", "Arroz", "Tomate", "Pollo"]
  var body: some View {
    let count = h.book.weeks.values.filter { !$0.lines.isEmpty }.count
    let comparable = h.book.comparisons().filter { $0.rows.count > 1 }.count
    let layout =
      textSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    VStack(spacing: 14) {
      Dates().padding(.horizontal, 10)
      BasketSummary(bill: bill)
      layout {
        Button {
          add = true
        } label: {
          Label("Añadir producto", systemImage: "plus").frame(maxWidth: .infinity)
        }.buttonStyle(.borderedProminent).tint(Color(red: 0, green: 0.50, blue: 0.35))
        Button {
          ticket = true
        } label: {
          Label("Ticket", systemImage: "receipt")
        }.buttonStyle(.bordered)
      }.buttonBorderShape(.capsule).controlSize(.large).font(.subheadline.weight(.semibold))
      layout {
        InsightButton(
          title: "Historial de compras",
          detail: count == 0 ? "Sin compras aún" : "\(count) sem. con compras",
          symbol: "clock.arrow.circlepath", color: .blue
        ) { archive = true }
        InsightButton(
          title: "Análisis de precios", detail: "\(comparable) productos comparados",
          symbol: "chart.line.uptrend.xyaxis", color: .orange
        ) { analysis = true }
      }.fixedSize(horizontal: false, vertical: true)
      if h.week.basket.isEmpty {
        HStack {
          Text("Compra rápida").font(.title3.bold())
          Spacer()
          Button("Ver catálogo") { add = true }.font(.subheadline).buttonStyle(.borderless)
        }.padding(.top, 5)
        LazyVGrid(
          columns: Array(
            repeating: GridItem(.flexible(), spacing: 10),
            count: textSize.isAccessibilitySize ? 1 : 2), spacing: 10
        ) {
          ForEach(foods.indices, id: \.self) { i in
            let f = Food(name: foods[i], unit: i == 0 ? "l" : i == 1 ? "ud" : "kg")
            Button {
              quick = f
            } label: {
              HStack(spacing: 6) {
                FoodArt(position: i)
                VStack(alignment: .leading, spacing: 3) {
                  Text(f.name).font(.subheadline.weight(.semibold))
                  if let q = h.book.prices(f).first {
                    Text(money(q.cents) + "/" + f.unit).font(.caption2).foregroundStyle(.secondary)
                      .lineLimit(1).minimumScaleFactor(0.8)
                  }
                }
                Spacer(minLength: 0)
                Image(systemName: "plus.circle.fill").foregroundStyle(.tint)
              }.padding(10).background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }.buttonStyle(.plain)
          }
        }
      }
    }
  }
}

struct Shopping: View {
  @State var quick: Food?
  @State var ticket = false
  @State var archive = false
  @State var analysis = false
  @Environment(Home.self) var h
  @State var add = false
  @State var detail: Food?
  var body: some View {
    let w = h.week
    let bill = Bill(w, h.book, h.store)
    List {
      PurchaseHome(
        add: $add, ticket: $ticket, quick: $quick, archive: $archive, analysis: $analysis,
        bill: bill
      )
      .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
      Section {
        ForEach(w.basket.keys.sorted { $0.name < $1.name }) { f in
          let q = bill.items[f]
          let n = w.basket[f] ?? 0
          let pantry = w.pantry.contains(f)
          let done = w.done.contains(f)
          HStack(spacing: 12) {
            Button(
              "Comprado",
              systemImage: pantry ? "house.fill" : done ? "checkmark.circle.fill" : "circle"
            ) {
              if pantry {
                h.week.pantry.remove(f)
              } else {
                h.week.mark(f, amount: n, quote: q)
              }
            }.labelStyle(.iconOnly).font(.title2)
            Button {
              detail = f
            } label: {
              HStack {
                VStack(alignment: .leading) {
                  if let q,
                    bill.fallback.contains(f) || h.stale.contains(f)
                      || q.date.timeIntervalSinceNow < -604800
                  {
                    small("Histórico · " + label(q.date))
                  }
                  if let q, q.quantity(n) > n + 0.00001 {
                    small("Comprar " + qty(q.quantity(n)) + " " + f.unit)
                  }
                  if q?.lidlPlus == true { small("Solo Lidl Plus") }
                  Text(f.name).bold().strikethrough(done)
                  if h.searching.contains(f) {
                    small("Buscando en 5 supermercados…")
                  } else if h.failed.contains(f) {
                    small("Consulta fallida · toca para reintentar")
                  } else if let result = h.reports[f] {
                    let count = result.values.filter {
                      ["ok", "plus", "fallback", "national", "catalog", "blocked_catalog"].contains(
                        $0)
                    }.count
                    small(
                      count == 0
                        ? "Sin precios nuevos en esta unidad"
                        : "Con precio · " + String(count) + " de 5")
                  }
                  small("\(qty(n)) \(f.unit) · " + (pantry ? "En casa" : q?.store ?? "Sin precio"))
                }
                Spacer()
                if h.busy.contains(f) { ProgressView() }
                if let q { Text(money(q.cost(n))).monospacedDigit() }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
              }.contentShape(Rectangle())
            }.foregroundStyle(.primary)
          }.buttonStyle(.borderless)
            .swipeActions {
              if w.extras[f] != nil {
                Button("Quitar extra", role: .destructive) { h.week.extras[f] = nil }
              }
              Button(pantry ? "Comprar" : "En casa") {
                if pantry { h.week.pantry.remove(f) } else { h.week.pantry.insert(f) }
              }.tint(.orange)
            }
        }
      } footer: {
        if !w.basket.isEmpty {
          Text(
            "Envases completos si se conoce el formato. El resto se estima por cantidad. Incluye lo marcado como comprado. Desliza para excluir lo que ya tienes."
          )
        }
      }
    }.navigationDestination(isPresented: $archive) { PurchaseArchive() }
      .navigationDestination(isPresented: $analysis) { PriceInsights() }
      .sheet(isPresented: $ticket) { Record() }
      .sheet(item: $quick) { food in AddFood(initial: food) }
      .navigationTitle("Mi compra").toolbar {
        NavigationLink {
          Family()
        } label: {
          Label("Familia y desplazamientos", systemImage: "person.2.fill")
        }
        NavigationLink {
          AboutChef()
        } label: {
          Label("Acerca de Chef Compra", systemImage: "info.circle")
        }
      }.sheet(isPresented: $add) { AddFood() }
      .sheet(item: $detail) { f in NavigationStack { History(food: f) } }
  }
}

struct PurchaseArchive: View {
  @Environment(Home.self) var h
  var body: some View {
    let weeks = h.book.weeks.filter { !$0.value.lines.isEmpty }.keys.sorted {
      $0.compare($1, options: .numeric) == .orderedDescending
    }
    List {
      if weeks.isEmpty {
        ContentUnavailableView(
          "Sin compras", systemImage: "basket",
          description: Text("Marca productos en la cesta para verlos aquí."))
      } else {
        small(
          "Abre un producto para confirmar el total de la línea del ticket. Los importes estimados no incluyen desplazamientos."
        )
      }
      ForEach(weeks, id: \.self) { k in
        let lines = h.book.weeks[k]?.lines ?? []
        let paid = lines.reduce(0) { $0 + ($1.paid ?? 0) }
        let estimate = lines.filter { $0.paid == nil }.reduce(0) { $0 + ($1.estimate ?? 0) }
        Section("Semana del " + k.split(separator: "-").reversed().joined(separator: "/")) {
          LabeledContent("Confirmado", value: money(paid)).bold()
          LabeledContent("Estimado sin confirmar", value: money(estimate))
          ForEach(lines) { item in
            NavigationLink {
              CorrectPurchase(week: k, item: item)
            } label: {
              VStack(alignment: .leading) {
                Text(item.food.name)
                small(
                  (item.store ?? "Sin tienda") + " · "
                    + (item.paid.map { money($0) + " pagado" } ?? item.estimate.map {
                      money($0) + " estimado"
                    } ?? "Sin importe"))
              }
            }
          }
        }
      }
    }.navigationTitle("Historial de compras").navigationBarTitleDisplayMode(.inline)
  }
}
struct CorrectPurchase: View {
  @Environment(Home.self) var h
  @Environment(\.dismiss) var dismiss
  let week: String
  var item: Purchase
  @State var paid: String
  @State var store: String
  init(week: String, item: Purchase) {
    self.week = week
    self.item = item
    _paid = State(initialValue: item.paid.map { qty(Double($0) / 100) } ?? "")
    _store = State(initialValue: item.store ?? "")
  }
  var body: some View {
    let n = Double(paid.clean.replacingOccurrences(of: ",", with: ".")) ?? -1
    Form {
      if let d = item.date { Text(d.formatted(date: .abbreviated, time: .shortened)) }
      if let amount = item.amount {
        LabeledContent("Cantidad", value: qty(amount) + " " + item.food.unit)
      }
      if let estimate = item.estimate {
        LabeledContent("Estimación inicial", value: money(estimate))
      }
      Picker("Comercio", selection: $store) {
        Text("Sin tienda").tag("")
        ForEach(shops, id: \.self) { Text($0) }
      }
      TextField("Total pagado (€)", text: $paid).keyboardType(.decimalPad)
      Button("Guardar importe") {
        var corrected = item
        corrected.paid = paid.clean.isEmpty ? nil : Int((n * 100).rounded())
        corrected.store = store.isEmpty ? nil : store
        h.book.weeks[week]?.confirm(corrected)
        dismiss()
      }.disabled(!paid.clean.isEmpty && !(0...100000).contains(n))
    }.navigationTitle(item.food.name)
  }
}

struct PriceInsights: View {
  @Environment(Home.self) var h
  @State var search = ""
  var body: some View {
    let rows = h.book.comparisons().filter {
      search.isEmpty || $0.food.name.key.contains(search.key)
    }
    List {
      small(
        "Último registro por comercio. Comprueba los formatos y variedades. Los cambios se calculan frente al primer precio de la misma referencia en los 30 días anteriores."
      )
      ForEach(rows) { item in
        DisclosureGroup {
          ForEach(item.rows) { trend in
            let q = trend.quote
            VStack(alignment: .leading) {
              LabeledContent(q.store, value: money(q.cents) + "/" + q.unit)
              ProgressView(value: Double(q.cents), total: Double(item.rows.last?.quote.cents ?? 1))
              small(q.source + " · " + label(q.date))
              if let delta = trend.delta, let old = trend.before {
                small(
                  (delta > 0 ? "+" : "") + money(delta) + " ("
                    + qty(100 * Double(delta) / Double(old.cents)) + " %) desde " + label(old.date))
              }
            }
          }
        } label: {
          VStack(alignment: .leading) {
            Text(item.food.name).bold()
            if let best = item.rows.first?.quote {
              small(best.store + " · " + money(best.cents) + "/" + best.unit)
            }
            small(item.rows.count > 1 ? "Diferencia " + money(item.spread) : "Una tienda")
          }
        }
      }
    }.searchable(text: $search).navigationTitle("Análisis de precios")
      .navigationBarTitleDisplayMode(.inline)
  }
}

struct AboutChef: View {
  @Environment(Home.self) var h
  @AppStorage("lastWeekSync") var weekSync = 0.0
  @AppStorage("lastProfileSync") var profileSync = 0.0
  @State var status = ""
  @State var busy = false
  @State var newer = false
  struct Release: Decodable {
    let version: String
    let build: Int
  }
  let version =
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
  let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
  func syncLabel(_ name: String, _ stamp: Double, _ linked: Bool, _ state: String) -> some View {
    VStack(alignment: .leading) {
      LabeledContent(name, value: linked ? state : "Sin vincular")
      if linked && stamp > 0 {
        small(Date(timeIntervalSince1970: stamp).formatted(date: .abbreviated, time: .shortened))
      }
    }
  }
  var body: some View {
    List {
      Section("Instalada") {
        LabeledContent("Versión", value: version + " (" + build + ")")
        LabeledContent("Publicación", value: "24 dic 2026")
        Button("Comprobar actualizaciones") {
          busy = true
          Task {
            defer { busy = false }
            do {
              let request = URLRequest(
                url: URL(string: endpoint + "/version.json")!,
                cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
              let (data, _) = try await URLSession.shared.data(for: request)
              let release = try JSONDecoder().decode(Release.self, from: data)
              newer = release.build > (Int(build) ?? 0)
              status =
                newer
                ? "Disponible " + release.version
                  + ". Instálala con Xcode o abre la aplicación web."
                : "Tienes la última versión publicada."
            } catch { status = "No se pudo comprobar. Revisa la conexión." }
          }
        }.disabled(busy)
        if !status.isEmpty { small(status) }
        Link("Abrir Chef Compra en la web", destination: URL(string: endpoint + "/")!)
      }
      Section("Última sincronización") {
        syncLabel("Lista familiar", weekSync, !h.family.isEmpty, h.syncStatus)
        syncLabel("Mis dispositivos", profileSync, !h.privateCode.isEmpty, h.profileState)
      }
      Section("Historial de novedades") {
        Text("1.3.0 · 24 dic 2026").bold()
        small("Menús por persona, estimaciones nutricionales y cremas preparadas.")
        Text("1.2.0 · 24 dic 2026").bold()
        small("Inicio ilustrado, accesos rápidos, navegación renovada y modo oscuro.")
        Text("1.1.0 · 24 dic 2026").bold()
        small(
          "Historial semanal, importes editables, análisis de precios y comprobación de versiones.")
        Text("1.0 · 24 dic 2026").bold()
        small("Sincronización entre dispositivos y exportación para la web.")
        Text("Inicial · 23 dic 2026").bold()
        small("Compra, menú, tickets y comparación de cinco supermercados.")
      }
    }.navigationTitle("Acerca de Chef Compra").navigationBarTitleDisplayMode(.inline)
  }
}
