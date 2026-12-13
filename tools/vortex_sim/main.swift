// 对比用不用漩涡（各 30 局）：swiftc -O Ripple/Game/*.swift tools/vortex_sim/main.swift -o /tmp/vortex_sim && /tmp/vortex_sim
import Foundation
func run(useVortex: Bool) -> [Double] {
 let p=Pond(); p.layout(width:430,height:932,top:140,bottom:880); p.start()
 var t=0.0, next=0.0, merges=0, swirlMerges=0, used=0, spawned=0
 while p.running && t<900 {
  p.update(1.0/60); t+=1.0/60
  if t>=next {
   if useVortex, let v = p.drops.first(where:{$0.vortex}), p.drops.filter({ !$0.vortex && hypot($0.x-v.x,$0.y-v.y) < 150*p.u }).count >= 5 {
     p.release(x:v.x,y:v.y,held:0.1)
   } else {
     p.release(x:.random(in:20...410),y:.random(in:160...860),held:.random(in:0.08...0.4))
   }
   next=t+0.45
  }
  for e in p.events { switch e { case .merge: merges+=1; if !p.swirls.isEmpty {swirlMerges+=1}; case .vortexStart: used+=1; case .vortexSpawn: spawned+=1; default: break } }
  p.events.removeAll()
 }
 return [t,Double(p.score),Double(merges),Double(swirlMerges),Double(used),Double(spawned)]
}
for use in [false,true] {
 var rs=(0..<30).map{_ in run(useVortex:use)}
 for (i,n) in ["time","score","merges","swirlMerges","used","spawned"].enumerated() { let v=rs.map{$0[i]}.sorted(); print(use ? "用漩涡":"不用", n, Int(v[5]), Int(v[15]), Int(v[25])) }
 _ = rs.popLast()
}
