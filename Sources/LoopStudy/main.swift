import Cocoa
import EventKit
import UniformTypeIdentifiers
import ImageIO

struct MascotFrames {
    static func idle(_ atlas: CGImage) -> [CGImage] {
        guard atlas.width == 1536, [1872,2288].contains(atlas.height) else { return [] }
        return (0..<6).compactMap { col in
            atlas.cropping(to:CGRect(x:col*192,y:0,width:192,height:208))
        }
    }
    static func load(_ url: URL) -> [NSImage] {
        guard let source=CGImageSourceCreateWithURL(url as CFURL,nil),let image=CGImageSourceCreateImageAtIndex(source,0,nil) else {return []}
        return idle(image).map{ NSImage(cgImage:$0,size:NSSize(width:192,height:208)) }
    }
    static func selfTest() {
        for height in [1872,2288] {
            guard let ctx=CGContext(data:nil,width:1536,height:height,bitsPerComponent:8,bytesPerRow:1536*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {preconditionFailure("Cannot create atlas test bitmap")}
            // Distinct color in each first-row cell verifies crop geometry, not only dimensions.
            for c in 0..<6 {
                ctx.setFillColor(red:CGFloat(c+1)/7,green:0,blue:0,alpha:0.5)
                ctx.fill(CGRect(x:c*192,y:height-208,width:192,height:208))
            }
            guard let atlas=ctx.makeImage() else {preconditionFailure("No test atlas")}
            let frames=idle(atlas)
            precondition(frames.count == 6 && frames.allSatisfy{$0.width == 192 && $0.height == 208})
            for i in 0..<6 {
                guard let out=CGContext(data:nil,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {preconditionFailure()}
                out.draw(frames[i],in:CGRect(x:0,y:0,width:1,height:1))
                guard let pixel=out.data?.assumingMemoryBound(to:UInt8.self) else {preconditionFailure()}
                precondition(abs(Int(pixel[0])-Int(Double(i+1)/7*127.5)) <= 2 && abs(Int(pixel[3])-128)<=2)
            }
            precondition(idle(frames[0]).isEmpty)
        }
    }
}
struct ReminderPolicy {
    static func conflicts(now: Date, start: Date, end: Date) -> Bool {
        start <= now.addingTimeInterval(900) && end > now.addingTimeInterval(-300)
    }
    static func slot(_ now: Date, calendar: Calendar, start: Int, end: Int, interval: Int, minute: Int) -> String? {
        guard interval > 0, (0...59).contains(minute), (0...23).contains(start), (0...23).contains(end), start <= end else { return nil }
        let d = calendar.dateComponents([.year,.month,.day,.hour,.minute,.second], from: now)
        guard let h = d.hour, let m = d.minute, h >= start, h <= end, (d.second ?? 60) < 25 else { return nil }
        let elapsed = (h-start)*60 + m - minute
        guard elapsed >= 0, elapsed % interval == 0, h < end || m <= minute else { return nil }
        return "\(d.year!)-\(d.month!)-\(d.day!)-\(h)-\(m)"
    }
    static func coverageIsKnown(verified: [String], current: [String]) -> Bool {
        !verified.isEmpty && verified.sorted() == current.sorted()
    }
}
if CommandLine.arguments.contains("--self-test") {
    let now = Date(timeIntervalSince1970: 100_000)
    precondition(ReminderPolicy.conflicts(now: now, start: now.addingTimeInterval(-60), end: now.addingTimeInterval(60)))
    precondition(ReminderPolicy.conflicts(now: now, start: now.addingTimeInterval(900), end: now.addingTimeInterval(1800)))
    precondition(!ReminderPolicy.conflicts(now: now, start: now.addingTimeInterval(901), end: now.addingTimeInterval(1800)))
    precondition(!ReminderPolicy.conflicts(now: now, start: now.addingTimeInterval(-1000), end: now.addingTimeInterval(-300)))
    precondition(!ReminderPolicy.coverageIsKnown(verified: [], current:["a"]))
    precondition(!ReminderPolicy.coverageIsKnown(verified: ["a"], current:["a","b"]))
    precondition(ReminderPolicy.coverageIsKnown(verified: ["a","b"], current:["b","a"]))
    var cal = Calendar(identifier:.gregorian); cal.timeZone = TimeZone(identifier:"Asia/Kolkata")!
    let f = ISO8601DateFormatter()
    func slot(_ t:String, interval:Int=60) -> String? {
        ReminderPolicy.slot(f.date(from:t)!, calendar:cal,start:12,end:21,interval:interval,minute:5)
    }
    precondition(slot("2026-12-28T06:35:05Z") != nil)
    precondition(slot("2026-12-28T07:05:05Z") == nil)
    precondition(slot("2026-12-28T07:05:05Z",interval:30) != nil)
    precondition(slot("2026-12-28T15:35:05Z") != nil)
    precondition(slot("2026-12-28T16:35:05Z") == nil)
    precondition(slot("2026-12-28T06:35:30Z") == nil)
    MascotFrames.selfTest()
    print("PASS: meeting boundaries, calendar coverage, hourly/half-hour scheduling, study window, stale-slot rejection, v1/v2 sprite crop and alpha.")
    exit(0)
}
final class StudyPanel: NSPanel {
    var dismissal: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { dismissal?() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { dismissal?() } else { super.keyDown(with:event) }
    }
}

final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let defaults = UserDefaults.standard
    private let store = EKEventStore()
    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    private var panel: StudyPanel?
    private var timer: Timer?
    private var animationTimer: Timer?
    private var lastSlot: String?
    private var wakeTime = Date()
    private var sessionActive = true
    private var permissionPending = false
    private let statusText = NSTextField(wrappingLabelWithString: "")
    private let titleField = NSTextField(string:"")
    private let promptField = NSTextField(string:"")
    private let startMenu = NSPopUpButton()
    private let endMenu = NSPopUpButton()
    private let minuteMenu = NSPopUpButton()
    private let cadenceMenu = NSPopUpButton()
    private let durationMenu = NSPopUpButton()
    private let mascotText = NSTextField(labelWithString:"")
    private var enabled: Bool { defaults.bool(forKey:"enabled") }
    private var pauseUntil: Date { defaults.object(forKey:"pauseUntil") as? Date ?? .distantPast }
    private var verified: [String] { defaults.stringArray(forKey:"verifiedCalendarIDs") ?? [] }
    private var permission: Bool { EKEventStore.authorizationStatus(for:.event) == .fullAccess }
    private var mascotURL: URL? {
        guard let folder = try? FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:false) else { return nil }
        return folder.appendingPathComponent("LoopStudy/mascot.png")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults:["enabled":false,"startHour":12,"endHour":21,"minute":5,"cadence":60,"duration":15,"title":"Time to study.","prompt":"One focused block. Start now."])
        statusItem = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        statusItem.button?.title = "◉ Loop"
        statusItem.button?.toolTip = "Loop Study"
        rebuildMenu()
        makeWindow()
        if CommandLine.arguments.contains("--ui-self-test") {
            precondition(window?.title == "Loop Study")
            precondition(window?.contentView?.subviews.isEmpty == false)
            precondition(startMenu.numberOfItems == 24 && endMenu.numberOfItems == 24)
            precondition(minuteMenu.numberOfItems == 60 && cadenceMenu.numberOfItems == 5)
            precondition(!enabled, "Fresh test defaults must start disabled")
            precondition(blockReason() != nil, "Unconfirmed calendar must suppress preview")
            print("PASS: launched AppKit settings window, 24-hour schedule controls, defaults off, calendar guard suppresses unknown coverage.")
            NSApp.terminate(nil)
            return
        }
        showSettings()
        timer = Timer.scheduledTimer(withTimeInterval:5,repeats:true) { [weak self] _ in self?.tick() }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName:NSWorkspace.didWakeNotification,object:nil,queue:.main){ [weak self] _ in self?.wakeTime = Date(); self?.dismiss() }
        ws.addObserver(forName:NSWorkspace.willSleepNotification,object:nil,queue:.main){ [weak self] _ in self?.dismiss() }
        ws.addObserver(forName:NSWorkspace.sessionDidResignActiveNotification,object:nil,queue:.main){ [weak self] _ in self?.sessionActive=false; self?.dismiss() }
        ws.addObserver(forName:NSWorkspace.sessionDidBecomeActiveNotification,object:nil,queue:.main){ [weak self] _ in self?.sessionActive=true; self?.wakeTime=Date() }
        NotificationCenter.default.addObserver(forName:.EKEventStoreChanged,object:nil,queue:.main){ [weak self] _ in
            guard let self=self else { return }
            if self.panel != nil && self.blockReason() != nil { self.dismiss() }
            self.refreshStatus()
        }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows:Bool)->Bool { showSettings();return true }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { false }

    private func rebuildMenu() {
        let menu=NSMenu()
        func add(_ title:String,_ selector:Selector) {
            let item=NSMenuItem(title:title,action:selector,keyEquivalent:"");item.target=self;menu.addItem(item)
        }
        let state=NSMenuItem(title:enabled ? "Reminders on":"Reminders off",action:nil,keyEquivalent:"");state.isEnabled=false;menu.addItem(state)
        add("Open settings",#selector(showSettings))
        add("Preview reminder",#selector(preview))
        add(enabled ? "Disable reminders":"Enable reminders",#selector(toggle))
        menu.addItem(.separator())
        add("Pause for one hour",#selector(pauseOne))
        add("Pause until tomorrow",#selector(pauseTomorrow))
        add("Resume",#selector(resume))
        menu.addItem(.separator())
        add("Quit Loop Study",#selector(quit))
        statusItem.menu=menu
    }
    private func label(_ s:String,size:CGFloat=13,weight:NSFont.Weight = .regular)->NSTextField {
        let label=NSTextField(wrappingLabelWithString:s); label.font=NSFont.systemFont(ofSize:size,weight:weight);return label
    }
    private func row(_ name:String,_ view:NSView)->NSStackView {
        let title=label(name,weight:.medium);title.widthAnchor.constraint(equalToConstant:145).isActive=true
        let stack=NSStackView(views:[title,view]);stack.orientation = .horizontal;stack.alignment = .centerY;stack.spacing=12
        return stack
    }
    private func button(_ title:String,_ action:Selector)->NSButton {
        let b=NSButton(title:title,target:self,action:action);b.bezelStyle = .rounded;return b
    }
    private func makeWindow() {
        let w=NSWindow(contentRect:NSRect(x:0,y:0,width:620,height:680),styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
        w.title="Loop Study";w.isReleasedWhenClosed=false;w.center();w.delegate=self
        let root=NSView();w.contentView=root
        let stack=NSStackView();stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=12;stack.translatesAutoresizingMaskIntoConstraints=false;root.addSubview(stack)
        let header=NSStackView();header.orientation = .horizontal;header.alignment = .centerY;header.spacing=14
        let icon=NSImageView();icon.image=NSImage(systemSymbolName:"pawprint.fill",accessibilityDescription:"Focus mascot");icon.contentTintColor = .systemTeal
        icon.widthAnchor.constraint(equalToConstant:52).isActive=true;icon.heightAnchor.constraint(equalToConstant:52).isActive=true;header.addArrangedSubview(icon)
        let intro=NSStackView(views:[label("Loop Study",size:28,weight:.bold),label("A gentle interruption for intentional focus.",size:14)]);intro.orientation = .vertical;intro.alignment = .leading;header.addArrangedSubview(intro);stack.addArrangedSubview(header)
        stack.addArrangedSubview(label("REMINDER SCHEDULE",size:11,weight:.semibold))
        for h in 0...23 { let name=String(format:"%02d:00",h);startMenu.addItem(withTitle:name);endMenu.addItem(withTitle:name) }
        for m in 0...59 { minuteMenu.addItem(withTitle:String(format:":%02d",m)) }
        for i in [15,30,60,90,120] { cadenceMenu.addItem(withTitle:"Every \(i) minutes");cadenceMenu.lastItem?.tag=i }
        for i in [10,15,20,30,45] { durationMenu.addItem(withTitle:"\(i) seconds");durationMenu.lastItem?.tag=i }
        stack.addArrangedSubview(row("Start hour",startMenu));stack.addArrangedSubview(row("End hour",endMenu))
        stack.addArrangedSubview(row("First minute",minuteMenu));stack.addArrangedSubview(row("Frequency",cadenceMenu))
        stack.addArrangedSubview(row("Overlay duration",durationMenu));stack.addArrangedSubview(label("Uses your Mac's current time zone. End hour stops at the chosen minute.",size:11))
        stack.addArrangedSubview(label("MAKE IT YOURS",size:11,weight:.semibold))
        titleField.placeholderString="Reminder title";promptField.placeholderString="Study prompt"
        titleField.widthAnchor.constraint(equalToConstant:360).isActive=true;promptField.widthAnchor.constraint(equalToConstant:360).isActive=true
        stack.addArrangedSubview(row("Title",titleField));stack.addArrangedSubview(row("Prompt",promptField))
        let mascotButtons=NSStackView(views:[button("Import image…",#selector(importMascot)),button("Use default",#selector(resetMascot)),mascotText]);mascotButtons.orientation = .horizontal;mascotButtons.spacing=8
        stack.addArrangedSubview(row("Mascot",mascotButtons))
        stack.addArrangedSubview(label("CALENDAR PROTECTION",size:11,weight:.semibold))
        statusText.font=NSFont.systemFont(ofSize:12);statusText.maximumNumberOfLines=3;statusText.widthAnchor.constraint(equalToConstant:560).isActive=true;stack.addArrangedSubview(statusText)
        let protection=NSStackView(views:[button("Set up calendars…",#selector(setupCalendar)),button("Pause 1 hour",#selector(pauseOne)),button("Resume",#selector(resume))]);stack.addArrangedSubview(protection)
        let actions=NSStackView(views:[button("Save settings",#selector(saveSettings)),button("Preview",#selector(preview)),button("Enable / disable",#selector(toggle))]);actions.spacing=12;stack.addArrangedSubview(actions)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:28),stack.trailingAnchor.constraint(lessThanOrEqualTo:root.trailingAnchor,constant:-28),stack.topAnchor.constraint(equalTo:root.topAnchor,constant:22),stack.bottomAnchor.constraint(lessThanOrEqualTo:root.bottomAnchor,constant:-18)])
        window=w;reloadFields();refreshStatus()
    }
    private func reloadFields() {
        startMenu.selectItem(at:defaults.integer(forKey:"startHour"));endMenu.selectItem(at:defaults.integer(forKey:"endHour"))
        minuteMenu.selectItem(at:defaults.integer(forKey:"minute"));cadenceMenu.selectItem(withTag:defaults.integer(forKey:"cadence"))
        durationMenu.selectItem(withTag:defaults.integer(forKey:"duration"));titleField.stringValue=defaults.string(forKey:"title") ?? "Time to study."
        promptField.stringValue=defaults.string(forKey:"prompt") ?? "One focused block. Start now."
        mascotText.stringValue=mascotURL.flatMap{FileManager.default.fileExists(atPath:$0.path) ? "Custom image" : nil} ?? "Default paw"
    }
    @objc private func showSettings() { window?.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true);refreshStatus() }
    @objc private func saveSettings() {
        guard startMenu.indexOfSelectedItem <= endMenu.indexOfSelectedItem else { alert("Check the schedule","Start hour must not be after end hour.");return }
        let title=titleField.stringValue.trimmingCharacters(in:.whitespacesAndNewlines),prompt=promptField.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !title.isEmpty,!prompt.isEmpty,title.count <= 100,prompt.count <= 200 else { alert("Check the message","Enter a title (up to 100 characters) and prompt (up to 200 characters).");return }
        defaults.set(startMenu.indexOfSelectedItem,forKey:"startHour");defaults.set(endMenu.indexOfSelectedItem,forKey:"endHour");defaults.set(minuteMenu.indexOfSelectedItem,forKey:"minute")
        defaults.set(cadenceMenu.selectedTag(),forKey:"cadence");defaults.set(durationMenu.selectedTag(),forKey:"duration")
        defaults.set(title,forKey:"title");defaults.set(prompt,forKey:"prompt");refreshStatus()
    }
    private func alert(_ title:String,_ info:String) {
        let a=NSAlert();a.messageText=title;a.informativeText=info;a.addButton(withTitle:"OK");NSApp.activate(ignoringOtherApps:true);a.runModal()
    }
    @objc private func setupCalendar() {
        guard !permissionPending else{return}
        if permission { confirmCoverage();return }
        permissionPending=true
        store.requestFullAccessToEvents { [weak self] granted,_ in
            DispatchQueue.main.async { guard let self=self else{return};self.permissionPending=false
                if granted { self.confirmCoverage() } else { self.alert("Calendar access required","Reminders remain suppressed. Allow full Calendar access in System Settings → Privacy & Security → Calendars.") }
                self.refreshStatus()
            }
        }
    }
    private func confirmCoverage() {
        let c=store.calendars(for:.event);guard !c.isEmpty else {alert("No calendars","Sync your meeting calendars before enabling reminders.");return}
        let a=NSAlert();a.messageText="Verify calendar coverage"
        a.informativeText="Confirm that all scheduled meetings and interviews are represented in these calendars:\n\n"+c.map{"\($0.source.title) / \($0.title)"}.joined(separator:"\n")+"\n\nFor unsynced or spontaneous calls, pause reminders manually."
        a.addButton(withTitle:"Confirm coverage");a.addButton(withTitle:"Cancel")
        if a.runModal() == .alertFirstButtonReturn { defaults.set(c.map(\.calendarIdentifier).sorted(),forKey:"verifiedCalendarIDs");refreshStatus() }
    }
    private func blockReason()->String? {
        if !sessionActive { return "Session inactive." }
        if Date() < pauseUntil { return "Paused." }
        guard permission else { return "Calendar access unavailable." }
        let c=store.calendars(for:.event)
        guard ReminderPolicy.coverageIsKnown(verified:verified,current:c.map(\.calendarIdentifier)) else { return "Calendar coverage needs confirmation." }
        let n=Date()
        let pred=store.predicateForEvents(withStart:n.addingTimeInterval(-300),end:n.addingTimeInterval(901),calendars:c)
        if store.events(matching:pred).contains(where:{$0.status != .canceled && ReminderPolicy.conflicts(now:n,start:$0.startDate,end:$0.endDate)}) { return "Calendar event active, within 15 minutes, or just ended." }
        return nil
    }
    private func refreshStatus() {
        let guardText=blockReason() ?? "Calendar protection ready."
        statusText.stringValue=(enabled ? "Reminders enabled. ":"Reminders disabled. ")+guardText
        rebuildMenu()
    }
    @objc private func preview() {
        if let reason=blockReason() { alert("Preview suppressed",reason);return };showOverlay()
    }
    @objc private func toggle() {
        if enabled { defaults.set(false,forKey:"enabled");dismiss();refreshStatus();return }
        guard permission,ReminderPolicy.coverageIsKnown(verified:verified,current:store.calendars(for:.event).map(\.calendarIdentifier)) else { alert("Calendar setup needed","Confirm coverage before enabling reminders.");return }
        defaults.set(true,forKey:"enabled");refreshStatus()
    }
    @objc private func pauseOne() { defaults.set(Date().addingTimeInterval(3600),forKey:"pauseUntil");dismiss();refreshStatus() }
    @objc private func pauseTomorrow() {
        defaults.set(Calendar.current.date(byAdding:.day,value:1,to:Calendar.current.startOfDay(for:Date())) ?? Date().addingTimeInterval(86400),forKey:"pauseUntil");dismiss();refreshStatus()
    }
    @objc private func resume() { defaults.removeObject(forKey:"pauseUntil");refreshStatus() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func importMascot() {
        let p=NSOpenPanel();p.allowsMultipleSelection=false;p.canChooseDirectories=false;p.allowedContentTypes=[.image]
        guard p.runModal() == .OK,let u=p.url,let image=NSImage(contentsOf:u),let tiff=image.tiffRepresentation,let bitmap=NSBitmapImageRep(data:tiff),let data=bitmap.representation(using:.png,properties:[:]),data.count<=20_000_000,let dest=mascotURL else {return}
        do {try FileManager.default.createDirectory(at:dest.deletingLastPathComponent(),withIntermediateDirectories:true);try data.write(to:dest,options:.atomic);reloadFields()}
        catch { alert("Image import failed",error.localizedDescription) }
    }
    @objc private func resetMascot() { if let u=mascotURL { try? FileManager.default.removeItem(at:u) };reloadFields() }
    private func tick() {
        if panel != nil && blockReason() != nil { dismiss() }
        guard enabled,sessionActive,Date().timeIntervalSince(wakeTime)>60,let slot=ReminderPolicy.slot(Date(),calendar:.current,start:defaults.integer(forKey:"startHour"),end:defaults.integer(forKey:"endHour"),interval:defaults.integer(forKey:"cadence"),minute:defaults.integer(forKey:"minute")),slot != lastSlot else {return}
        lastSlot=slot
        if blockReason()==nil { showOverlay() }
    }
    private func dismiss() { animationTimer?.invalidate();animationTimer=nil;panel?.orderOut(nil);panel=nil }
    @objc private func startStudy() { dismiss() }
    private func showOverlay() {
        guard panel==nil,let screen=NSScreen.main,blockReason()==nil else{return}
        let frame=screen.frame
        let w=StudyPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        w.level = .floating;w.isOpaque=false;w.backgroundColor=NSColor(calibratedRed:0.035,green:0.06,blue:0.09,alpha:0.97);w.collectionBehavior=[.moveToActiveSpace]
        w.dismissal={ [weak self] in self?.dismiss() }
        let root=NSView(frame:NSRect(origin:.zero,size:frame.size));w.contentView=root
        let stack=NSStackView();stack.orientation = .vertical;stack.alignment = .centerX;stack.spacing=20;stack.translatesAutoresizingMaskIntoConstraints=false;root.addSubview(stack)
        let iv=NSImageView();iv.imageScaling = .scaleProportionallyUpOrDown
        if let u=mascotURL,let image=NSImage(contentsOf:u) {
            let frames=MascotFrames.load(u)
            if frames.count == 6 {
                iv.image=frames[0]
                var frame=0
                animationTimer=Timer.scheduledTimer(withTimeInterval:0.16,repeats:true){ [weak iv] _ in
                    frame=(frame+1)%frames.count;iv?.image=frames[frame]
                }
            } else { iv.image=image }
        } else { iv.image=NSImage(systemSymbolName:"pawprint.fill",accessibilityDescription:"Focus mascot");iv.contentTintColor = .systemTeal }
        let size=min(180,frame.height*0.23);iv.widthAnchor.constraint(equalToConstant:size).isActive=true;iv.heightAnchor.constraint(equalToConstant:size).isActive=true;stack.addArrangedSubview(iv)
        func overlayLabel(_ text:String,_ fontSize:CGFloat,_ color:NSColor)->NSTextField {
            let l=NSTextField(wrappingLabelWithString:text);l.font=NSFont.systemFont(ofSize:fontSize,weight:.semibold);l.textColor=color;l.alignment = .center;l.maximumNumberOfLines=4;l.widthAnchor.constraint(lessThanOrEqualToConstant:frame.width*0.8).isActive=true;return l
        }
        stack.addArrangedSubview(overlayLabel(defaults.string(forKey:"title") ?? "Time to study.",min(44,frame.width/22),.white))
        stack.addArrangedSubview(overlayLabel(defaults.string(forKey:"prompt") ?? "One focused block. Start now.",24,NSColor(calibratedWhite:0.82,alpha:1)))
        let buttons=NSStackView(views:[button("Start studying",#selector(startStudy)),button("Snooze 1 hour",#selector(pauseOne))]);buttons.spacing=14;stack.addArrangedSubview(buttons)
        stack.addArrangedSubview(overlayLabel("Esc to dismiss · closes automatically",14,NSColor(calibratedWhite:0.65,alpha:1)))
        NSLayoutConstraint.activate([stack.centerXAnchor.constraint(equalTo:root.centerXAnchor),stack.centerYAnchor.constraint(equalTo:root.centerYAnchor)])
        panel=w;w.setFrame(frame,display:true);w.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline:.now()+Double(defaults.integer(forKey:"duration"))){[weak self,weak w] in if self?.panel === w { self?.dismiss() }}
    }
}
let app=NSApplication.shared
app.setActivationPolicy(CommandLine.arguments.contains("--ui-self-test") ? .accessory : .regular)
let controller=AppController()
app.delegate=controller
app.run()
