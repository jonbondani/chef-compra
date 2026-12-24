import Foundation
import CryptoKit
let path=URL(fileURLWithPath:CommandLine.arguments[1])
let k=SymmetricKey(data:SHA256.hash(data:Data("TEST".utf8)))
var week=Week()
let food=Food(name:"Arroz",unit:"kg")
week.extras[food]=1
week.plan(1,Meal(dish:"Arroz con pollo",people:2,ingredients:recipes["Arroz con pollo"]))
let profile=PrivateProfile(custom:["Propia":[food:0.1]],codes:["12345678":food],history:[],expiry:[food:Date()],travel:50,lidlPlus:true,cp:"28001")
func exchange<T:Codable>(_ v:T,_ file:String)throws -> T{
 let url=path.appendingPathComponent(file)
 if CommandLine.arguments.count==2{
   try AES.GCM.seal(JSONEncoder().encode(v),using:k).combined!.write(to:url)
   return v
 }
 let bytes=try AES.GCM.open(AES.GCM.SealedBox(combined:Data(contentsOf:url)),using:k)
 return try JSONDecoder().decode(T.self,from:bytes)
}
let w=try exchange(SharedWeek(week:week,revision:1),"week")
let p=try exchange(SharedProfile(profile:profile,revision:1),"profile")
if CommandLine.arguments.count>2{
 precondition(w.week.done.contains(food) && w.week.meals[1]?.people==4)
 precondition(p.profile.custom["Propia"]?[food]==0.1 && p.profile.cp=="28002")
 print("OK Swift → WebCrypto → Swift")
}
if CommandLine.arguments.count == 2 {
  let book=Book(weeks:["2026-12-21":week],history:[Quote(store:"Dia",cents:125,source:"Usuario · manual",name:"Arroz",unit:"kg")],custom:profile.custom,codes:profile.codes,expiry:profile.expiry)
  try JSONEncoder().encode(book).write(to:path.appendingPathComponent("Chef.json"))
}
