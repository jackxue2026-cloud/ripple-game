// 自动乱点试玩 20 局：swiftc -O Ripple/Game/*.swift tools/pond_sim/main.swift -o /tmp/pond_sim && /tmp/pond_sim
var times:[Double]=[];var scores:[Int]=[];var maxL:[Int]=[]
for _ in 0..<20 {
 let p=Pond(); p.layout(width:430,height:932,top:140,bottom:880); p.start()
 var t=0.0, next=0.0
 while p.running && t<900 {
  p.update(1.0/60); t+=1.0/60
  if t>=next { p.release(x:.random(in:20...410),y:.random(in:160...860),held:.random(in:0.08...0.4)); next=t+0.45 }
  p.events.removeAll()
 }
 times.append(t);scores.append(p.score);maxL.append(p.maxLevel)
}
print("time",times.map{Int($0)}.sorted());print("score",scores.sorted());print("maxL",maxL.sorted())
