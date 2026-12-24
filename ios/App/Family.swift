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
          UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastWeekSync")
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
      UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastWeekSync")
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
      Transfer()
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
            .disabled(
              UUID(uuidString: code.clean) == nil || code.clean.uppercased() == h.privateCode)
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

extension Home {
  var privateProfile: PrivateProfile {
    PrivateProfile(
      custom: book.custom ?? [:], codes: book.codes ?? [:],
      history: book.history.filter { $0.source.hasPrefix("Usuario") }, expiry: book.expiry ?? [:],
      travel: book.travel ?? 0, lidlPlus: book.lidlPlus ?? false, cp: postalCode)
  }
  func acceptProfile(_ snapshot: SharedProfile, token: String, apply: Bool) {
    var copy = book
    if apply {
      let p = snapshot.profile
      copy.custom = p.custom
      copy.codes = p.codes
      copy.expiry = p.expiry
      copy.lidlPlus = p.lidlPlus
      copy.travel = p.travel
      copy.history = copy.history.filter { !$0.source.hasPrefix("Usuario") } + p.history
      postalCode = p.cp
    }
    var versions = copy.profileVersions ?? [:]
    versions[token] = snapshot
    copy.profileVersions = versions
    book = copy
  }
  func syncProfile() async {
    guard !profileBusy, profileConflict == nil, !privateCode.isEmpty, privateCode != family else {
      return
    }
    profileBusy = true
    defer { profileBusy = false }
    let code = privateCode
    let token = SHA256.hash(data: Data(("chef:" + code + "profile-v1").utf8)).map {
      String(format: "%02x", $0)
    }.joined()
    let secret = SymmetricKey(data: SHA256.hash(data: Data(code.utf8)))
    let prior = book.profileVersions?[token]
    let before = privateProfile
    var request = URLRequest(
      url: URL(string: endpoint + "/family.php")!, cachePolicy: .reloadIgnoringLocalCacheData,
      timeoutInterval: 15)
    request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    do {
      let (bytes, r) = try await URLSession.shared.data(for: request)
      guard code == privateCode, before == privateProfile else { return }
      var rev = 0
      if (r as? HTTPURLResponse)?.statusCode == 200 {
        let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: bytes), using: secret)
        let remote = try JSONDecoder().decode(SharedProfile.self, from: plain)
        rev = remote.revision
        if before == remote.profile || before == prior?.profile {
          if prior?.revision != rev || before != remote.profile {
            acceptProfile(remote, token: token, apply: true)
          }
          profileState = "Al día"
          UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastProfileSync")
          return
        }
        if prior?.revision != rev {
          profileConflict = remote
          profileToken = token
          profileState = "Revisa las dos versiones"
          return
        }
      } else if (r as? HTTPURLResponse)?.statusCode != 204 {
        throw URLError(.badServerResponse)
      }
      let next = SharedProfile(profile: before, revision: rev + 1)
      request.httpMethod = "POST"
      request.setValue(String(rev), forHTTPHeaderField: "X-Revision")
      request.httpBody = try AES.GCM.seal(JSONEncoder().encode(next), using: secret).combined
      let (_, response) = try await URLSession.shared.data(for: request)
      guard privateCode == code else { return }
      guard (response as? HTTPURLResponse)?.statusCode == 204 else {
        throw URLError(.cannotWriteToFile)
      }
      acceptProfile(next, token: token, apply: false)
      profileState = "Al día"
      UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastProfileSync")
    } catch { profileState = "Pendiente de sincronizar" }
  }
}

struct Transfer: View {
  @Environment(Home.self) var h
  @State var code = ""
  @State var exportURL: URL?
  var body: some View {
    Section("Mis dispositivos") {
      if h.privateCode.isEmpty {
        Button("Crear código privado") { h.privateCode = UUID().uuidString }
        TextField("Código privado de la web", text: $code).textInputAutocapitalization(.never)
          .autocorrectionDisabled()
        Button("Vincular") {
          if let uuid = UUID(uuidString: code.clean) { h.privateCode = uuid.uuidString }
        }.disabled(UUID(uuidString: code.clean) == nil || code.clean.uppercased() == h.family)
      } else {
        Text(h.profileState)
        ShareLink(item: h.privateCode) {
          Label("Compartir código de mis dispositivos", systemImage: "square.and.arrow.up")
        }
        if let remote = h.profileConflict {
          Button("Usar datos remotos") {
            h.acceptProfile(remote, token: h.profileToken, apply: true)
            h.profileConflict = nil
          }
          Button("Conservar los de este iPhone") {
            h.acceptProfile(remote, token: h.profileToken, apply: false)
            h.profileConflict = nil
          }
        }
        Button("Desvincular", role: .destructive) {
          h.privateCode = ""
          h.profileConflict = nil
        }
      }
      small(
        "Este código da acceso a tus precios manuales, recetas, preferencias, códigos de barras y caducidades. Guárdalo aparte del código familiar."
      )
    }
    Section("Migrar a la web") {
      Button("Preparar copia de todas las semanas") {
        do {
          var copy = h.book
          copy.synced = nil
          copy.profileVersions = nil
          var json =
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(copy)) as? [String: Any]
            ?? [:]
          json["cp"] = h.postalCode
          let url = URL.temporaryDirectory.appending(path: "Chef-Compra.json")
          try JSONSerialization.data(withJSONObject: json).write(
            to: url, options: [.atomic, .completeFileProtection])
          exportURL = url
        } catch { h.message = "No se pudo preparar la copia." }
      }
      if let url = exportURL { ShareLink(item: url) { Text("Guardar copia en Archivos") } }
      small(
        "En la web abre Ajustes y elige Importar copia de Chef Compra. Hazlo antes de vincular los códigos."
      )
    }
  }
}
