import Foundation
import CoreGraphics
let h = Control.zoom.next, v = h.next
precondition(h == .horizontal && v == .vertical && v.next == .zoom)
let right = h.move(.zero,zoom:2,forward:true)
precondition(right.width < 0 && right.height == 0)
precondition(h.move(right,zoom:2,forward:false) == .zero)
let up = v.move(right,zoom:2,forward:false)
precondition(up.width == right.width && up.height > 0)
precondition(v.move(up,zoom:2,forward:true) == right)
var pos = CGSize.zero
for _ in 0..<100 {
    pos = h.move(pos,zoom:2,forward:true)
    pos = v.move(pos,zoom:2,forward:false)
}
precondition(pos == CGSize(width:-0.5,height:0.5))
print("PiP pan tests passed")
