import Foundation

let rice = Food(name: "Arroz", unit: "kg")
var book = Book(
  history: try JSONDecoder().decode(
    [Quote].self, from: Data(contentsOf: URL(fileURLWithPath: "App/Prices.json"))))
precondition(book.prices(rice).count == 2)
var week = Week()
week.extras[rice] = 1
week.plan(0, Meal(dish: "Arroz con pollo", people: 2))
week.plan(1, Meal(dish: "Arroz con pollo", people: 3))
precondition(abs(week.basket[rice]! - 1.4) < 0.00001)
week.plan(1, nil)
week.plan(0, Meal(dish: "Arroz con pollo", people: 1))
precondition(week.basket[rice] == 1.08)
week.plan(0, nil)
precondition(week.basket == [rice: 1])
book.history.append(Quote(store: "Dia", cents: 100, source: "test", name: "ARROZ", unit: "kg"))
precondition(Bill(week, book, "").total == 100)
precondition(Bill(week, book, "Carrefour").extra == 15)
precondition(Bill(week, book, "Lidl").fallback.contains(rice))
week.pantry.insert(rice)
precondition(Bill(week, book, "").total == 0)
book.weeks["1"] = week
let restored = try JSONDecoder().decode(Book.self, from: JSONEncoder().encode(book))
precondition(restored.weeks["1"]?.pantry == [rice])
print("OK · menú, cantidades, precios, despensa y persistencia")
let chicken = Food(name: "Pollo", unit: "kg")
var weekly = Week()
weekly.extras[chicken] = 1
let original = book.prices(chicken).first!
precondition(
  !book.record(Quote(store: "Dia", cents: 0, source: "Sin catálogo", name: "Pollo", unit: "kg")))
let historical = Bill(weekly, book, "Lidl")
precondition(historical.total == original.cents && historical.fallback.contains(chicken))
precondition(historical.items[chicken]?.store == "Dia")
var pack = original
pack.pack = 0.5
precondition(pack.quantity(0.61) == 1)
var travel = Book()
travel.history = [
  Quote(store: "Dia", cents: 100, source: "test", name: "Arroz", unit: "kg"),
  Quote(store: "Carrefour", cents: 120, source: "test", name: "Arroz", unit: "kg"),
  Quote(store: "Carrefour", cents: 200, source: "test", name: "Pollo", unit: "kg"),
]
weekly.extras[rice] = 1
precondition(Bill(weekly, travel, "").total == 300)
travel.travel = 50
precondition(Bill(weekly, travel, "").total == 320)
let menu = book.suggest(Week(), people: 2, budget: 20000, avoid: "pollo", prefer: "pasta")!
precondition(menu.meals.count == 14 && menu.basket[chicken] == nil)
precondition(book.suggest(Week(), people: 3, budget: 1, avoid: "", prefer: "") == nil)
print("OK · pollo, formatos, desplazamientos y preferencias")
var offers = Book()
offers.history = [
  Quote(store: "Lidl", cents: 700, source: "Test", lidlPlus: true, name: "Pollo", unit: "kg")
]
precondition(offers.prices(chicken).isEmpty)
offers.lidlPlus = true
precondition(offers.prices(chicken).first?.cents == 700)
offers.history[0].date = Date(timeIntervalSinceNow: -90000)
precondition(offers.prices(chicken).isEmpty)
var checked = Week()
checked.extras[chicken] = 0.5
checked.mark(chicken, amount: 0.5, quote: original)
precondition(checked.lines.first?.estimate == original.cost(0.5))
var receipt = checked.lines[0]
receipt.paid = 271
checked.confirm(receipt)
let after = try JSONDecoder().decode(Week.self, from: JSONEncoder().encode(checked))
precondition(after.lines[0].paid == 271)
checked.mark(chicken, amount: 0.5, quote: nil)
precondition(checked.lines.isEmpty)
var sample = Book()
var previous = original
previous.date = original.date.addingTimeInterval(-86400)
previous.cents += 20
sample.history = [original, previous]
precondition(sample.comparisons().first?.rows.first?.delta == -20)
print("OK · historial de compra y análisis de precios")

let familyBook = Book(
  history: try JSONDecoder().decode(
    [Quote].self, from: Data(contentsOf: URL(fileURLWithPath: "App/Prices.json"))))
var familyWeek = Week()
familyWeek.plan(0, Meal(dish: "Arroz con pollo", people: 2))
let personal = Preferences(person: "Ana", protein: "high", lean: true, mild: true, cream: "Aldi")
let combined = familyBook.suggest(
  familyWeek, people: 1, budget: 15000, avoid: "", prefer: "", prefs: personal)!
precondition(combined.meals.count == 15 && combined.meals[0] == familyWeek.meals[0])
precondition(combined.basket[Food(name: "Crema de verduras Aldi", unit: "l")] == 0.4)
precondition(!personal.accepts(recipes["Arroz con pollo"]!, "pollo picante"))
for i in 0..<14 {
  let m = macros(combined.menu("Ana", i)!.ingredients!)!
  precondition(m[1] >= 20 && m[3] <= 10)
}
print("OK · menú personal, cremas y nutrición")
let aldi = try String(contentsOfFile: "../pwa/tests/fixtures/ticket-aldi-ocr.txt", encoding: .utf8)
  .split(separator: "\n").map { String($0).clean }.filter { !$0.isEmpty }
precondition(detectShop(aldi) == "Aldi")
precondition(detectShop(["A L D I", "Gracias, buen dia"]) == "Aldi")
precondition(detectShop(["Merca media", "comedia"]) == nil)
precondition(detectShop(["DIA RETAIL ESPAÑA"]) == "Dia")
let scanned = parseTicket(aldi)
precondition(scanned.items.count == 20)
let byName = Dictionary(scanned.items.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
precondition(byName["MANDARINA GRANEL"]?.unit == "kg" && byName["MANDARINA GRANEL"]?.cents == 225)
precondition(byName["BANANA"]?.cents == 135)
precondition(byName["QUESO COTTAGE MARGUIZ0"]?.cents == 199)
precondition(byName["ECO LECHE SEMI SIN LAC"]?.cents == 139)
precondition(byName["MEJILLON NATURAL 14 18"]?.cents == 199 && byName["MEJILLON NATURAL 14 18"]!.review)
precondition(byName["PISTACHOS TOSTADO 2006"]!.review && byName["HUEVOS M GALLINAS SUEL"]!.review)
precondition(scanned.discount == -50)
let clean = parseTicket([
  "A L D I", "0,766 kg x 2,25 €/kg", "MANDARINA GRANEL 1,72 € 2", "Desc. -0,50 €",
  "1,482 kg x 1,35 €/kg", "BANANA 2,00 € 2", "2 x 1,99 €", "QUESO COTTAGE MARGUI20 3,98 € 2",
  "PORCIONES DE SALMON SI 7,89 € 3", "2 x 1,99 €", "MEJILLON NATURAL 14 18 3,98 € 3",
  "ECO LECHE SEMI SIN LAC 1,39 € 2", "A PAGAR 20,46 €",
])
precondition(clean.items.count == 6 && clean.items.allSatisfy { !$0.review })
precondition(clean.total == 2046 && clean.matches)
let split = parseTicket([
  "ALDI", "Lu-Do: 09:00", "CALDO DE POLLO", "0,69 € 3", "2 x 1,99 €", "MEJILLON NATURAL",
  "3,98 € 3",
])
precondition(split.items.map(\.name) == ["CALDO DE POLLO", "MEJILLON NATURAL"])
precondition(split.items.map(\.cents) == [69, 199] && split.items[1].amount == 2)
let weight = parseTicket(["i 0,766 kg x 2,725 €/kg", "MANDARINA GRANEL 1,72 € 2"])
precondition(weight.items.count == 1 && weight.items[0].unit == "kg")
precondition(weight.items[0].cents == 225 && weight.items[0].review)
var bought = Book()
bought.history = [
  Quote(store: "Aldi", cents: 69, source: "Usuario · ticket", name: "Caldo de pollo", unit: "ud"),
  Quote(store: "Aldi", cents: 129, source: "Usuario · ticket", name: "Banana", unit: "kg"),
  Quote(store: "Dia", cents: 135, source: "Usuario · ticket", name: "Banana", unit: "kg"),
]
precondition(
  bought.ticketSummary(
    [
      TicketItem(name: "CALDO DE POLLO", cents: 69), TicketItem(name: "BANANA", unit: "kg", cents: 135),
      TicketItem(name: "SALMON", cents: 789),
    ], "Aldi") == TicketSummary(fresh: 1, up: 1, down: 0, same: 1))
precondition(
  ticketReport(TicketSummary(fresh: 12, up: 1, down: 2, same: 3), imported: 18, of: 20, store: "Aldi")
    == "Importados 18 de 20 precios en Aldi · 12 nuevos · 3 actualizados (2 bajan, 1 suben) · 3 mantenidos · 2 sin importar.")
print("OK · tickets: comercio, líneas, pesos, total y resumen")

var plannerWeek = Week()
let savedDish = Meal(dish: "Arroz con pollo", people: 2, ingredients: [rice: 0.3])
for slot in [28, 1, 15, 14] { plannerWeek.plan(slot, savedDish) }
precondition(plannerWeek.slots(for: 0) == [0, 14, 28])
precondition(plannerWeek.slots(for: 1) == [1, 15])
precondition(plannerWeek.slots(for: 13) == [13])
precondition(book.dishes(for: nil) == book.dishes)
precondition(book.dishes(for: savedDish)[savedDish.dish] == [rice: 0.3])
let legacy = Meal(dish: savedDish.dish, people: 1)
precondition(book.dishes(for: legacy)[legacy.dish] == recipes[legacy.dish])
let missing = Meal(dish: "Receta retirada", people: 1)
precondition(book.dishes(for: missing)[missing.dish] == [:])
let empty = Meal(dish: savedDish.dish, people: 1, ingredients: [:])
precondition(book.dishes(for: empty)[empty.dish] == [:])
print("OK · turnos adicionales y recetas guardadas del planificador")
