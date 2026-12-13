// 自动乱点连玩 40 局，看任务多快被做完：swiftc -O Ripple/Game/*.swift tools/mission_sim/main.swift -o /tmp/mission_sim && /tmp/mission_sim
var board = MissionBoard.fresh
var prog:[Int]=[]
for _ in 0..<40 {
 let p=Pond(); p.layout(width:430,height:932,top:140,bottom:880); p.start()
 var t=0.0, next=0.0
 while p.running && t<900 {
  p.update(1.0/60); t+=1.0/60
  if t>=next { p.release(x:.random(in:20...410),y:.random(in:160...860),held:.random(in:0.08...0.4)); next=t+0.45 }
  for m in board.check(p.stats) { p.addBonus(m.bonus) }
  p.events.removeAll()
 }
 board.endRun(); prog.append(board.totalDone)
}
print(prog); print(board.missions.map{$0.text})
