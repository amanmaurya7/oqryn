import AppKit

@main enum PromptKeyTests {
    @MainActor static func main() {
        let editor = PromptTextView(frame:NSRect(x:0,y:0,width:200,height:100))
        var sends = 0
        editor.onSend = { sends += 1 }
        editor.string = "Hello"
        editor.setSelectedRange(NSRange(location:5,length:0))
        func event(_ flags: NSEvent.ModifierFlags = [], key: UInt16 = 36) -> NSEvent {
            NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,windowNumber:0,context:nil,characters:"\r",charactersIgnoringModifiers:"\r",isARepeat:false,keyCode:key)!
        }
        editor.keyDown(with:event())
        precondition(sends == 1 && editor.string == "Hello")
        editor.keyDown(with:event(.shift))
        precondition(sends == 1 && editor.string == "Hello\n")
        editor.keyDown(with:event(.command))
        precondition(sends == 2 && editor.string == "Hello\n")
        editor.keyDown(with:event([],key:76))
        precondition(sends == 3)
        print("PASS: Return and keypad Enter send; Shift-Return inserts a newline")
    }
}
