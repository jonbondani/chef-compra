import CryptoKit
import SwiftUI

let endpoint = "https://reclamatucomunidad.com/chef"

extension Home {
  func sync() async {
    guard !family.isEmpty, !syncing, conflict == nil else { return }
    syncing = true
    defer { syncing = false }
    let code = family
    let today = key
    let initial = week
    let token = SHA256.hash(data: Data(("chef:" + code + today).utf8)).map {
      String(format: "%02x", $0)
    }.joined()
    let secret = SymmetricKey(data: SHA256.hash(data: Data(code.utf8)))
    let prior = book.synced?[token]
    var request = URLRequest(
      url: URL(string: endpoint + "/family.php")!, cachePolicy: .reloadIgnoringLocalCacheData,
      timeoutInterval: 12)
    request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    do {
      let (data, response) = try await URLSession.shared.data(for: request)
      guard family == code, key == today, week == initial else { return }
      let status = (response as? HTTPURLResponse)?.statusCode
      var rev = 0
      if status == 200 {
        let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: secret)
        let remote = try JSONDecoder().decode(SharedWeek.self, from: plain)
        rev = remote.revision
        if remote.week == initial || (prior?.week == initial && !forceUpload)
          || (prior == nil && initial == Week())
        {
          if prior != remote { remember(remote, token) }
          forceUpload = false
          syncStatus = "Al día"
          return
        }
        if prior?.revision != rev && !forceUpload {
          conflict = remote
          conflictKey = token
          syncStatus = "Hay dos versiones. Elige cuál conservar."
          return
        }
      } else if status != 204 {
        throw URLError(.badServerResponse)
      }
      let next = SharedWeek(week: initial, revision: rev + 1)
      request.httpMethod = "POST"
      request.setValue(String(rev), forHTTPHeaderField: "X-Revision")
      request.httpBody = try AES.GCM.seal(JSONEncoder().encode(next), using: secret).combined
      let (_, reply) = try await URLSession.shared.data(for: request)
      guard family == code, key == today else { return }
      forceUpload = false
      guard (reply as? HTTPURLResponse)?.statusCode == 204 else {
        throw URLError(.cannotWriteToFile)
      }
      var saved = book.synced ?? [:]
      saved[token] = next
      book.synced = saved
      syncStatus = "Al día"
    } catch { syncStatus = "Sin conexión familiar · cambios en el iPhone" }
  }
  func remember(_ shared: SharedWeek, _ token: String) {
    var saved = book.synced ?? [:]
    saved[token] = shared
    book.synced = saved
    week = shared.week
  }
}

struct Family: View {
  @Environment(Home.self) var h
  @State var code = ""
  var body: some View {
    Form {
      Section("Desplazamiento") {
        Stepper(
          "Por tienda adicional · " + money(h.book.travel ?? 0),
          value: Binding(get: { h.book.travel ?? 0 }, set: { h.book.travel = $0 }), in: 0...5000,
          step: 25)
      }
      Section("Lista familiar") {
        if h.family.isEmpty {
          Button("Crear grupo") { h.family = UUID().uuidString }
          TextField("Código de invitación", text: $code).textInputAutocapitalization(.never)
          Button("Unirme") { if let id = UUID(uuidString: code.clean) { h.family = id.uuidString } }
            .disabled(UUID(uuidString: code.clean) == nil)
        } else {
          Text(h.syncStatus)
          ShareLink(item: h.family) {
            Label("Compartir código privado", systemImage: "person.badge.plus")
          }
          if let remote = h.conflict {
            Button("Usar la lista familiar") {
              h.remember(remote, h.conflictKey)
              h.conflict = nil
            }
            Button("Sustituir la lista familiar por la mía", role: .destructive) {
              h.forceUpload = true
              h.conflict = nil
            }
          }
          Button("Salir del grupo", role: .destructive) {
            h.family = ""
            h.conflict = nil
            h.forceUpload = false
          }
        }
      }
      small(
        "Quien tenga el código podrá leer y editar la lista y el menú de cada semana abierta. Se sincronizan cada 5 segundos con la app activa. Tus precios y fotos son privados."
      )
    }.navigationTitle("Familia y viajes")
  }
}
