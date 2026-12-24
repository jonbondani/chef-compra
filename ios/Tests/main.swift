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
