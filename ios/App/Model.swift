import Foundation

let shops = ["Mercadona", "Carrefour", "Dia", "Lidl", "Aldi"]
let units = ["kg", "l", "ud"]
extension String {
  var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  var key: String {
    clean.folding(
      options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
  }
  var number: Double? {
    guard let n = Double(clean.replacingOccurrences(of: ",", with: ".")), n.isFinite, n > 0,
      n <= 100000
    else { return nil }
    return n
  }
}
struct Food: Codable, Hashable, Identifiable {
  var name: String
  var unit: String
  var id: String { name.key + "|" + unit }
  static func == (a: Self, b: Self) -> Bool { a.id == b.id }
  func hash(into h: inout Hasher) { h.combine(id) }
}
struct Quote: Codable, Identifiable, Equatable {
  var store: String
  var cents: Int
  var source: String
  var lidlPlus: Bool? = nil
  var pack: Double? = nil
  var ean: String? = nil
  var date = Date()
  var name: String
  var unit: String
  var food: Food { Food(name: name, unit: unit) }
  var id: String { food.id + store + String(date.timeIntervalSince1970) }
}
// USDA SR Legacy per 100 g, whiting as a proxy for hake. Dia vegetable soup reference for all three stores.
let nutritionJSON =
  #"{"pepino|kg": [15.0, 0.65, 3.63, 0.11], "calabaza|kg": [26.0, 1.0, 6.5, 0.1], "espinacas|kg": [23.0, 2.86, 3.63, 0.39], "arroz|kg": [365.0, 7.13, 79.95, 0.66], "pasta|kg": [371.0, 13.04, 74.67, 1.51], "ajo|kg": [149.0, 6.36, 33.06, 0.5], "champinones|kg": [22.0, 3.09, 3.26, 0.34], "calabacin|kg": [17.0, 1.21, 3.11, 0.32], "cebolla|kg": [40.0, 1.1, 9.34, 0.1], "patata|kg": [77.0, 2.05, 17.49, 0.09], "brocoli|kg": [34.0, 2.82, 6.64, 0.37], "zanahoria|kg": [41.0, 0.93, 9.58, 0.24], "tomate|kg": [18.0, 0.88, 3.89, 0.2], "pollo|kg": [120.0, 22.5, 0.0, 2.62], "queso|kg": [393.0, 26.96, 1.44, 30.99], "leche|l": [50.0, 3.3, 4.8, 1.98], "huevos|ud": [143.0, 12.56, 0.72, 9.51], "aceite de oliva|l": [884.0, 0.0, 0.0, 100.0], "lentejas|kg": [352.0, 24.63, 63.35, 1.06], "salmon|kg": [142.0, 19.84, 0.0, 6.34], "atun|kg": [86.0, 19.44, 0.0, 0.96], "merluza|kg": [90.0, 18.31, 0.0, 1.31], "garbanzos|kg": [378.0, 20.47, 62.95, 6.04], "pan|kg": [266.0, 8.85, 49.42, 3.33], "crema de verduras carrefour|l": [52, 1.1, 4.7, 2.9], "crema de verduras dia|l": [52, 1.1, 4.7, 2.9], "crema de verduras aldi|l": [52, 1.1, 4.7, 2.9]}"#
let nutrients = try! JSONDecoder().decode([String: [Double]].self, from: Data(nutritionJSON.utf8))
func macros(_ basket: Basket) -> [Double]? {
  guard !basket.isEmpty else { return nil }
  var result = [0.0, 0, 0, 0]
  for (food, n) in basket {
    guard let row = nutrients[food.id] else { return nil }
    let factor = food.unit == "ud" ? 0.5 : food.name.key == "aceite de oliva" ? 9.1 : 10
    for i in 0..<4 { result[i] += row[i] * n * factor }
  }
  return result
}
func nutritionLabel(_ basket: Basket) -> String {
  guard let m = macros(basket) else { return "Sin estimación nutricional" }
  return String(format: "≈ %.0f kcal · P %.1f · HC %.1f · G %.1f g", m[0], m[1], m[2], m[3])
}
struct Preferences: Equatable {
  var person = ""
  var protein = ""
  var lean = false
  var mild = false
  var cream = ""
  func accepts(_ basket: Basket, _ names: String) -> Bool {
    if mild
      && names.range(
        of:
          #"\b(picant\w*|chiles?|chilis?|guindillas?|jalapenos?|cayena|aji|tabasco|sriracha|curry|wasabi|habanero|spicy|chipotle)\b"#,
        options: .regularExpression) != nil
    {
      return false
    }
    if protein.isEmpty && !lean { return true }
    guard let m = macros(basket) else { return false }
    return (protein.isEmpty || (protein == "high" ? m[1] >= 20 : m[1] >= 10 && m[1] < 20))
      && (!lean || m[3] <= 10)
  }
}
extension Week {
  func slots(for base: Int) -> [Int] {
    let extras = meals.keys.filter { $0 >= 14 && $0 % 14 == base }
    return [base] + extras.sorted()
  }

  func nextSlot(_ base: Int) -> Int {
    var i = base
    while meals[i] != nil { i += 14 }
    return i
  }
  func menu(_ person: String, _ base: Int) -> Meal? {
    meals.first { $0.key % 14 == base && ($0.value.person ?? "").key == person.key }?.value
  }
}
struct Meal: Codable, Equatable {
  var dish: String
  var people: Int
  var ingredients: Basket? = nil
  var person: String? = nil
}
typealias Basket = [Food: Double]
func ingredient(_ name: String, _ amount: Double, _ unit: String = "kg") -> (Food, Double) {
  (Food(name: name, unit: unit), amount)
}
let recipes: [String: Basket] = [
  "Lentejas con arroz": [ingredient("Lentejas", 0.08), ingredient("Arroz", 0.04)],
  "Pollo con calabacín": [
    ingredient("Pollo", 0.15), ingredient("Calabacín", 0.2), ingredient("Patata", 0.15),
  ],
  "Pasta con espinacas y pollo": [
    ingredient("Pasta", 0.08), ingredient("Pollo", 0.1), ingredient("Espinacas", 0.08),
  ],
  "Arroz con pollo": [
    ingredient("Arroz", 0.08), ingredient("Pollo", 0.15), ingredient("Tomate", 0.1),
  ],
  "Tortilla de patata": [
    ingredient("Huevos", 2, "ud"), ingredient("Patata", 0.2), ingredient("Cebolla", 0.05),
  ],
  "Crema de calabacín": [
    ingredient("Calabacín", 0.25), ingredient("Patata", 0.08), ingredient("Leche", 0.1, "l"),
  ],
  "Lentejas con verduras": [
    ingredient("Lentejas", 0.09), ingredient("Zanahoria", 0.08), ingredient("Cebolla", 0.04),
  ],
  "Pasta con tomate": [
    ingredient("Pasta", 0.1), ingredient("Tomate", 0.15), ingredient("Queso", 0.03),
  ],
  "Merluza al horno": [ingredient("Merluza", 0.18), ingredient("Patata", 0.15)],
  "Revuelto de espinacas": [ingredient("Huevos", 2, "ud"), ingredient("Espinacas", 0.12)],
  "Ensalada de pollo": [
    ingredient("Pollo", 0.12), ingredient("Tomate", 0.15), ingredient("Espinacas", 0.08),
  ],
  "Tostada de queso": [
    ingredient("Pan", 0.08), ingredient("Queso", 0.05), ingredient("Tomate", 0.06),
  ],
].mapValues { Dictionary(uniqueKeysWithValues: $0) }

struct Week: Codable, Equatable {
  var purchases: [Purchase]?
  var extras = Basket()
  var meals = [Int: Meal]()
  var done = Set<Food>()
  var pantry = Set<Food>()
  var basket: Basket {
    var result = extras
    for meal in meals.values {
      for (food, n) in meal.ingredients ?? recipes[meal.dish] ?? [:] {
        result[food, default: 0] += n * Double(meal.people)
      }
    }
    return result
  }
  mutating func plan(_ slot: Int, _ meal: Meal?) {
    let old = basket
    meals[slot] = meal
    for (f, n) in basket where n > (old[f] ?? 0) + 0.000001 {
      done.remove(f)
      pantry.remove(f)
    }
  }
}
struct Book: Codable {
  var profileVersions: [String: SharedProfile]?
  var synced: [String: SharedWeek]?
  var weeks = [String: Week]()
  var history = [Quote]()
  var custom: [String: Basket]?
  var codes: [String: Food]?
  var expiry: [Food: Date]?
  var lidlPlus: Bool?
  var travel: Int?
  var dishes: [String: Basket] { recipes.merging(custom ?? [:]) { a, _ in a } }
  func dishes(for meal: Meal?) -> [String: Basket] {
    var choices = dishes
    if let meal {
      let ingredients: Basket = meal.ingredients ?? choices[meal.dish] ?? [:]
      choices[meal.dish] = ingredients
    }
    return choices
  }

  func prices(_ food: Food) -> [Quote] {
    let rows = history.filter {
      $0.food == food && $0.cents > 0
        && ($0.lidlPlus != true || (lidlPlus == true && $0.date.timeIntervalSinceNow > -86400))
    }.sorted { $0.date > $1.date }
    var seen = Set<String>()
    return rows.filter { seen.insert($0.store).inserted }.sorted {
      ($0.cents, $0.store) < ($1.cents, $1.store)
    }
  }
}
extension Quote {
  func quantity(_ n: Double) -> Double {
    guard let size = pack ?? (unit == "ud" ? 1 : nil), size > 0 else { return n }
    return ceil(n / size - 1e-10) * size
  }
  func cost(_ n: Double) -> Int { Int((Double(cents) * quantity(n)).rounded()) }
}

struct Bill {
  var items = [Food: Quote]()
  var total = 0
  var extra = 0
  var missing = 0
  var trips = 0
  var fallback = Set<Food>()
  init(_ week: Week, _ book: Book, _ store: String) {
    let travel = book.travel ?? 0
    var candidates = [(Food, Double, [Quote])]()
    for (f, n) in week.basket where !week.pantry.contains(f) {
      let prices = book.prices(f).sorted { ($0.cost(n), $0.store) < ($1.cost(n), $1.store) }
      guard !prices.isEmpty else {
        missing += 1
        continue
      }
      candidates.append((f, n, prices))
    }
    let stores = Array(Set(candidates.flatMap { $0.2.map(\.store) })).sorted()
    var minimum = Int.max
    for mask in 0..<(store.isEmpty ? (1 << stores.count) : 1) {
      let allowed = Set(stores.indices.filter { mask & (1 << $0) != 0 }.map { stores[$0] })
      var picks = [Food: Quote]()
      var sum = 0
      var delta = 0
      var estimated = Set<Food>()
      for (f, n, prices) in candidates {
        if let q = prices.first(where: {
          store.isEmpty ? allowed.contains($0.store) : $0.store == store
        }) {
          picks[f] = q
          sum += q.cost(n)
          delta += q.cost(n) - prices[0].cost(n)
        } else if !store.isEmpty, let last = prices.max(by: { $0.date < $1.date }) {
          picks[f] = last
          estimated.insert(f)
          sum += last.cost(n)
        }
      }
      let fee = max(0, Set(picks.values.map(\.store)).count - 1) * travel
      if picks.count == candidates.count && sum + fee < minimum {
        minimum = sum + fee
        items = picks
        total = minimum
        extra = delta
        trips = fee
        fallback = estimated
      }
    }
  }
}

extension Book {
  mutating func record(_ quote: Quote) -> Bool {
    guard quote.cents > 0, shops.contains(quote.store) else { return false }
    let old = prices(quote.food).first { $0.store == quote.store }
    guard old?.date != quote.date else { return false }
    history.append(quote)
    return old.map { $0.date < quote.date && quote.cents < $0.cents } ?? false
  }

  func suggest(
    _ current: Week, people: Int, budget: Int, avoid: String, prefer: String,
    prefs: Preferences = Preferences()
  ) -> Week? {
    let excluded = avoid.key.split(separator: ",").map { String($0).clean }.filter { !$0.isEmpty }
    let favorites = prefer.key.split(separator: ",").map { String($0).clean }.filter { !$0.isEmpty }
    var choices = [(Meal, Int, Bool)]()
    var available = dishes
    let soup = "Crema de verduras " + prefs.cream
    if !prefs.cream.isEmpty {
      for (side, n) in [("Pollo", 0.12), ("Lentejas", prefs.protein == "medium" ? 0.05 : 0.08)] {
        available[soup + " con " + side.lowercased()] = Dictionary(uniqueKeysWithValues: [
          ingredient(soup, 0.2, "l"), ingredient(side, n),
        ])
      }
    }
    for (title, basket) in available {
      let names = title.key + " " + basket.keys.map { $0.name.key }.joined(separator: " ")
      let search =
        names
        + (title.hasPrefix(soup + " con ")
          ? " leche queso apio patata zanahoria calabacin cebolla puerro" : "")
      guard prefs.accepts(basket, names) else { continue }
      if excluded.contains(where: { search.contains($0) }) { continue }
      let meal = Meal(
        dish: title, people: people, ingredients: basket,
        person: prefs.person.clean.isEmpty ? nil : prefs.person.clean)
      var w = Week()
      w.plan(0, meal)
      let bill = Bill(w, self, "")
      if bill.missing == 0 {
        choices.append((meal, bill.total, favorites.contains(where: { names.contains($0) })))
      }
    }
    guard let cheapest = choices.map({ $0.1 }).min() else { return nil }
    var result = current
    result.meals = current.meals.filter { ($0.value.person ?? "").key != prefs.person.key }
    var remaining = budget - Bill(result, self, "").total
    for slot in 0..<14 {
      let creamNight = !prefs.cream.isEmpty && [3, 9].contains(slot)
      let eligible = choices.filter { $0.0.dish.hasPrefix(soup + " con ") == creamNight }
      guard !eligible.isEmpty else { return nil }
      let sorted = eligible.sorted { a, b in
        func score(_ x: (Meal, Int, Bool)) -> Int {
          result.meals.values.filter { $0.dish == x.0.dish }.count * 4 + (x.2 ? 0 : 2)
            + (result.menu(prefs.person, slot - 1)?.dish == x.0.dish ? 10 : 0)
        }
        return (score(a), a.1, a.0.dish) < (score(b), b.1, b.0.dish)
      }
      let pick =
        sorted.first { $0.1 + (13 - slot) * cheapest <= remaining } ?? sorted.min { $0.1 < $1.1 }!
      result.plan(result.nextSlot(slot), pick.0)
      remaining -= pick.1
    }
    let bill = Bill(result, self, "")
    return bill.missing == 0 && bill.total <= budget ? result : nil
  }
}
struct SharedWeek: Codable, Equatable {
  var week: Week
  var revision: Int
}

struct SearchResult: Decodable {
  let prices: [Quote]
  let status: [String: String]
  static func description(_ code: String?) -> String {
    switch code {
    case "ok": return "Precio encontrado"
    case "fallback": return "Precio de otra zona"
    case "members_only": return "Solo con Lidl Plus"
    case "plus": return "Precio Lidl Plus"
    case "national": return "Sin zona confirmada"
    case "blocked": return "Consulta bloqueada"
    case "blocked_catalog": return "Catálogo · consulta bloqueada"
    case "catalog": return "Catálogo de referencia"
    case "empty": return "Sin coincidencia comparable"
    default: return "No disponible"
    }
  }
}

struct PrivateProfile: Codable, Equatable {
  var custom: [String: Basket]
  var codes: [String: Food]
  var history: [Quote]
  var expiry: [Food: Date]
  var travel: Int
  var lidlPlus: Bool
  var cp: String
}
struct SharedProfile: Codable {
  let profile: PrivateProfile
  let revision: Int
}

struct Purchase: Codable, Equatable, Identifiable {
  var food: Food
  var amount: Double?
  var date: Date?
  var store: String?
  var estimate: Int?
  var paid: Int?
  var id: String { food.id }
}
extension Week {
  var lines: [Purchase] {
    done.subtracting(pantry).map { f in purchases?.first { $0.food == f } ?? Purchase(food: f) }
      .sorted { $0.food.name < $1.food.name }
  }
  mutating func mark(_ food: Food, amount: Double, quote: Quote?) {
    var saved = (purchases ?? []).filter { $0.food != food }
    if done.contains(food) {
      done.remove(food)
    } else {
      done.insert(food)
      saved.append(
        Purchase(
          food: food, amount: amount, date: Date(), store: quote?.store,
          estimate: quote?.cost(amount)))
    }
    purchases = saved
  }
  mutating func confirm(_ item: Purchase) {
    purchases = (purchases ?? []).filter { $0.food != item.food } + [item]
  }
}

struct PriceTrend: Identifiable {
  let quote: Quote
  let before: Quote?
  var id: String { quote.id }
  var delta: Int? { before.map { quote.cents - $0.cents } }
}
struct Comparison: Identifiable {
  let food: Food
  let rows: [PriceTrend]
  var id: String { food.id }
  var spread: Int { (rows.last?.quote.cents ?? 0) - (rows.first?.quote.cents ?? 0) }
}
extension Book {
  func comparisons() -> [Comparison] {
    let grouped = Dictionary(grouping: history, by: { $0.food })
    return grouped.compactMap { food, all -> Comparison? in
      var subset = Book()
      subset.history = all
      subset.lidlPlus = lidlPlus
      let current = subset.prices(food)
      guard !current.isEmpty else { return nil }
      let rows = current.map { q in
        let first = all.filter {
          $0.store == q.store && $0.source == q.source && $0.pack == q.pack
            && ($0.lidlPlus ?? false) == (q.lidlPlus ?? false) && $0.date < q.date
            && q.date.timeIntervalSince($0.date) <= 30 * 86400
        }.min { $0.date < $1.date }
        return PriceTrend(quote: q, before: first)
      }
      return Comparison(food: food, rows: rows)
    }.sorted { $0.spread > $1.spread }
  }
}

// MARK: - Tickets

struct TicketItem: Identifiable, Equatable {
  let id = UUID()
  var name: String
  var unit = "ud"
  var amount = 1.0
  var total: Int?
  var cents: Int?
  var review = false
  var price = ""
  var on = false
}
struct Ticket: Equatable {
  var items = [TicketItem]()
  var discount = 0
  var total: Int?
  var sum = 0
  var matches: Bool { total != nil && total == sum }
}
struct TicketSummary: Equatable {
  var fresh = 0
  var up = 0
  var down = 0
  var same = 0
}
private struct Found {
  var groups: [String]
  var range: Range<String.Index>
}
private func find(_ s: String, _ pattern: String) -> Found? {
  guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
    let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
    let whole = Range(m.range, in: s)
  else { return nil }
  let groups = (0..<m.numberOfRanges).map { i in
    Range(m.range(at: i), in: s).map { String(s[$0]) } ?? ""
  }
  return Found(groups: groups, range: whole)
}
private func strip(_ s: String, _ pattern: String) -> String {
  guard let f = find(s, pattern) else { return s }
  return s.replacingCharacters(in: f.range, with: "")
}
private func euros(_ s: String) -> Int {
  Int(((Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0) * 100).rounded())
}

func detectShop(_ lines: [String]) -> String? {
  for l in lines {
    let k = l.key
    let words = k.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    let compact = String(k.filter(\.isLetter))
    if let s = shops.first(where: { words.contains($0.key) || compact == $0.key }) { return s }
  }
  return nil
}

func parseTicket(_ lines: [String]) -> Ticket {
  struct Rule {
    var kg: Bool
    var amount: Double
    var cents: Int?
  }
  var t = Ticket()
  var names = [(String, Rule?)]()
  var prices = [Int]()
  var pending: Rule?
  func add(_ name: String, _ cents: Int?, _ rule: Rule?) {
    var it = TicketItem(name: name, total: cents, cents: cents)
    if let rule, rule.kg {
      it.unit = "kg"
      it.amount = rule.amount
      it.cents = rule.cents ?? cents.map { Int((Double($0) / rule.amount).rounded()) }
      it.review =
        rule.cents == nil
        || cents.map { abs(rule.amount * Double(rule.cents!) - Double($0)) > 2 } ?? false
    } else if let rule {
      it.amount = rule.amount
      it.cents = rule.cents
      if let cents, let c = rule.cents, abs(rule.amount * Double(c) - Double(cents)) > 1 {
        it.review = true
        it.cents = Int((Double(cents) / rule.amount).rounded())
      }
    } else {
      it.review = cents == nil
    }
    t.items.append(it)
  }
  for raw in lines {
    let l = raw.clean
    let k = l.key
    if let w = find(l, #"(\d+[.,]\d+)\s*kg\s*[x×]\s*([\d.,]*)"#) {
      pending = Rule(
        kg: true, amount: Double(w.groups[1].replacingOccurrences(of: ",", with: ".")) ?? 1,
        cents: find(w.groups[2], #"^\d+[.,]\d{2}$"#) != nil ? euros(w.groups[2]) : nil)
      continue
    }
    if let m = find(
      l, #"^(?:[^\d\s]{1,2}\s+)?\W*(\d{1,2})\s*[x×]\s*(\d+[.,]\d{2})(?!\d)\s*(?:€|e)?\s*$"#)
    {
      pending = Rule(kg: false, amount: Double(m.groups[1]) ?? 1, cents: euros(m.groups[2]))
      continue
    }
    let p = find(l, #"(-?\d+[.,]\d{2})(?!\d)\s*(?:€|e|eur)?\s*[a-z0-9]{0,2}\s*$"#)
    if find(k, #"\b(desc|dto|descuento)\b"#) != nil {
      if let p { t.discount -= abs(euros(p.groups[1])) }
      continue
    }
    if find(
      k,
      #"\b(total|pagar|pagr|iva|base|entregado|cambio|tarjeta|efectivo|contactless|subtotal|importe|horario|avenida|cif|nif|factura|operacion)\b"#
    ) != nil {
      if let p, find(k, #"\b(total|pagar)\b"#) != nil { t.total = euros(p.groups[1]) }
      continue
    }
    let broken = p == nil && find(l, #"€|\d[.,]\d"#) != nil
    var label = p.map { String(l[..<$0.range.lowerBound]) } ?? l
    if broken { label = strip(label, #"\s+\d[\d.,]*\s*(?:€|e)?[\p{L}\d]*\s*\d?\s*$"#) }
    label = strip(strip(label, #"^(?:\S(?:\s+|$))+"#), #"^[^\p{L}]+"#).clean
    if label.filter(\.isLetter).count >= 3 {
      if let p {
        add(label, euros(p.groups[1]), pending)
      } else if broken {
        add(label, nil, pending)
      } else if !prices.isEmpty {
        add(label, prices.removeFirst(), pending)
      } else {
        names.append((label, pending))
        pending = nil
        continue
      }
      pending = nil
    } else if let p {
      if let last = names.popLast() {
        add(last.0, euros(p.groups[1]), last.1)
      } else {
        prices.append(euros(p.groups[1]))
      }
    }
  }
  t.sum =
    t.items.reduce(0) { $0 + ($1.total ?? Int(($1.amount * Double($1.cents ?? 0)).rounded())) }
    + t.discount
  return t
}

extension Book {
  func ticketSummary(_ items: [TicketItem], _ store: String) -> TicketSummary {
    var s = TicketSummary()
    for it in items {
      let food = Food(name: it.name, unit: it.unit)
      let old = history.filter { $0.food == food && $0.store == store && $0.cents > 0 }
        .max { $0.date < $1.date }
      guard let old, let cents = it.cents else {
        s.fresh += 1
        continue
      }
      if old.cents == cents {
        s.same += 1
      } else if cents > old.cents {
        s.up += 1
      } else {
        s.down += 1
      }
    }
    return s
  }
}

func ticketReport(_ s: TicketSummary, imported: Int, of read: Int, store: String) -> String {
  let changed = s.up + s.down
  var parts = ["Importados \(imported) de \(read) precios en \(store)", "\(s.fresh) nuevos"]
  parts.append(changed > 0 ? "\(changed) actualizados (\(s.down) bajan, \(s.up) suben)" : "0 actualizados")
  parts.append("\(s.same) mantenidos")
  parts.append("\(read - imported) sin importar")
  return parts.joined(separator: " · ") + "."
}
