import SwiftUI
import GameController
import CoreGraphics
import AppKit

// MARK: - Configuration Model

struct KeyMapping: Codable {
    var buttons: [String: String]
    var leftStick: [String: String]
    var rightStick: [String: String]
    var triggers: [String: String]
    var dpad: [String: String]
    
    static var `default`: KeyMapping {
        KeyMapping(
            buttons: [
                "A": "space",
                "B": "escape",
                "X": "e",
                "Y": "r",
                "LB": "q",
                "RB": "f",
                "Menu": "escape",
                "Options": "tab",
                "LS": "shift",
                "RS": "ctrl"
            ],
            leftStick: [
                "up": "w",
                "down": "s",
                "left": "a",
                "right": "d"
            ],
            rightStick: [
                "up": "up",
                "down": "down",
                "left": "left",
                "right": "right"
            ],
            triggers: [
                "LT": "q",
                "RT": "e"
            ],
            dpad: [
                "up": "up",
                "down": "down",
                "left": "left",
                "right": "right"
            ]
        )
    }
}

// MARK: - Key Code to Name

let keyCodeToName: [UInt16: String] = [
    0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x",
    8: "c", 9: "v", 11: "b", 12: "q", 13: "w", 14: "e", 15: "r",
    16: "y", 17: "t", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
    23: "5", 25: "9", 26: "7", 28: "8", 29: "0", 31: "o", 32: "u",
    34: "i", 35: "p", 37: "l", 38: "j", 40: "k", 45: "n", 46: "m",
    49: "space", 53: "escape", 48: "tab", 56: "shift", 59: "ctrl",
    58: "alt", 55: "cmd", 36: "enter", 51: "backspace", 117: "delete",
    126: "up", 125: "down", 123: "left", 124: "right",
    122: "f1", 120: "f2", 99: "f3", 118: "f4", 96: "f5", 97: "f6",
    98: "f7", 100: "f8", 101: "f9", 109: "f10", 103: "f11", 111: "f12"
]

// MARK: - App State

class AppState: ObservableObject {
    @Published var isConnected = false
    @Published var controllerName = ""
    @Published var isMappingActive = false
    @Published var lastInput = ""
    @Published var logs: [String] = []
    
    @Published var mapping: KeyMapping
    @Published var capturingFor: String? = nil
    
    private let configPath: URL
    
    init() {
        let homeDir = FileManager.default.homeDirectoryForCurrentUser
        configPath = homeDir.appendingPathComponent(".map-controller-config.json")
        
        if let data = try? Data(contentsOf: configPath),
           let loaded = try? JSONDecoder().decode(KeyMapping.self, from: data) {
            mapping = loaded
        } else {
            mapping = .default
        }
    }
    
    func save() {
        if let data = try? JSONEncoder().encode(mapping) {
            try? data.write(to: configPath)
        }
        log("💾 Config saved")
    }
    
    func resetToDefaults() {
        mapping = .default
        save()
        log("🔄 Reset to defaults")
    }
    
    func log(_ message: String) {
        DispatchQueue.main.async {
            self.logs.append(message)
            if self.logs.count > 50 {
                self.logs.removeFirst()
            }
        }
    }
    
    func getKey(for input: String) -> String? {
        if let key = mapping.buttons[input], !key.isEmpty { return key }
        if let key = mapping.triggers[input], !key.isEmpty { return key }
        
        if input.hasPrefix("LeftStick") {
            let dir = input.replacingOccurrences(of: "LeftStick", with: "").lowercased()
            if let key = mapping.leftStick[dir], !key.isEmpty { return key }
        }
        if input.hasPrefix("RightStick") {
            let dir = input.replacingOccurrences(of: "RightStick", with: "").lowercased()
            if let key = mapping.rightStick[dir], !key.isEmpty { return key }
        }
        if input.hasPrefix("Dpad") {
            let dir = input.replacingOccurrences(of: "Dpad", with: "").lowercased()
            if let key = mapping.dpad[dir], !key.isEmpty { return key }
        }
        return nil
    }
    
    func setMapping(_ inputId: String, key: String) {
        let parts = inputId.split(separator: ".")
        guard parts.count == 2 else { return }
        
        let dict = String(parts[0])
        let keyName = String(parts[1])
        
        switch dict {
        case "buttons": mapping.buttons[keyName] = key
        case "triggers": mapping.triggers[keyName] = key
        case "leftStick": mapping.leftStick[keyName] = key
        case "rightStick": mapping.rightStick[keyName] = key
        case "dpad": mapping.dpad[keyName] = key
        default: break
        }
        
        log("🔧 \(keyName) → \(key)")
    }
    
    func getMapping(_ inputId: String) -> String {
        let parts = inputId.split(separator: ".")
        guard parts.count == 2 else { return "" }
        
        let dict = String(parts[0])
        let keyName = String(parts[1])
        
        switch dict {
        case "buttons": return mapping.buttons[keyName] ?? ""
        case "triggers": return mapping.triggers[keyName] ?? ""
        case "leftStick": return mapping.leftStick[keyName] ?? ""
        case "rightStick": return mapping.rightStick[keyName] ?? ""
        case "dpad": return mapping.dpad[keyName] ?? ""
        default: return ""
        }
    }
}

// MARK: - Input Simulator (Keyboard + Mouse)

class KeyboardSimulator {
    private var pressedKeys: Set<String> = []
    
    private let keyCodeMap: [String: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7,
        "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15,
        "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22,
        "5": 23, "9": 25, "7": 26, "8": 28, "0": 29, "o": 31, "u": 32,
        "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
        "space": 49, "escape": 53, "esc": 53, "tab": 48, "shift": 56,
        "ctrl": 59, "control": 59, "alt": 58, "option": 58, "cmd": 55,
        "command": 55, "enter": 36, "return": 36, "backspace": 51,
        "delete": 117, "up": 126, "down": 125, "left": 123, "right": 124,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97,
        "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111
    ]
    
    private let mouseButtons: Set<String> = ["mouse1", "mouse2", "mouse3", "leftclick", "rightclick", "middleclick"]
    
    func press(_ keyName: String) {
        let key = keyName.lowercased()
        guard !pressedKeys.contains(key) else { return }
        
        // Check if it's a mouse button
        if mouseButtons.contains(key) {
            pressedKeys.insert(key)
            pressMouseButton(key, down: true)
            return
        }
        
        // Keyboard key
        guard let keyCode = keyCodeMap[key] else { return }
        pressedKeys.insert(key)
        
        if let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true) {
            event.post(tap: .cghidEventTap)
        }
    }
    
    func release(_ keyName: String) {
        let key = keyName.lowercased()
        guard pressedKeys.contains(key) else { return }
        pressedKeys.remove(key)
        
        // Check if it's a mouse button
        if mouseButtons.contains(key) {
            pressMouseButton(key, down: false)
            return
        }
        
        // Keyboard key
        guard let keyCode = keyCodeMap[key] else { return }
        
        if let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false) {
            event.post(tap: .cghidEventTap)
        }
    }
    
    private func pressMouseButton(_ button: String, down: Bool) {
        let mouseLocation = CGEvent(source: nil)?.location ?? .zero
        
        let mouseButton: CGMouseButton
        let eventTypeDown: CGEventType
        let eventTypeUp: CGEventType
        
        switch button {
        case "mouse1", "leftclick":
            mouseButton = .left
            eventTypeDown = .leftMouseDown
            eventTypeUp = .leftMouseUp
        case "mouse2", "rightclick":
            mouseButton = .right
            eventTypeDown = .rightMouseDown
            eventTypeUp = .rightMouseUp
        case "mouse3", "middleclick":
            mouseButton = .center
            eventTypeDown = .otherMouseDown
            eventTypeUp = .otherMouseUp
        default:
            return
        }
        
        let eventType = down ? eventTypeDown : eventTypeUp
        if let event = CGEvent(mouseEventSource: nil, mouseType: eventType, mouseCursorPosition: mouseLocation, mouseButton: mouseButton) {
            event.post(tap: .cghidEventTap)
        }
    }
    
    func releaseAll() {
        for key in pressedKeys {
            if mouseButtons.contains(key) {
                pressMouseButton(key, down: false)
            } else if let keyCode = keyCodeMap[key] {
                if let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false) {
                    event.post(tap: .cghidEventTap)
                }
            }
        }
        pressedKeys.removeAll()
    }
}

// MARK: - Controller Manager

class ControllerManager: ObservableObject {
    let state: AppState
    let keyboard = KeyboardSimulator()
    
    private var leftStickState: [String: Bool] = ["up": false, "down": false, "left": false, "right": false]
    private var rightStickState: [String: Bool] = ["up": false, "down": false, "left": false, "right": false]
    private var triggerState: [String: Bool] = ["LT": false, "RT": false]
    
    private let stickDeadzone: Float = 0.5
    private let triggerThreshold: Float = 0.5
    
    init(state: AppState) {
        self.state = state
        setupNotifications()
        
        for controller in GCController.controllers() {
            handleControllerConnected(controller)
        }
        
        GCController.startWirelessControllerDiscovery { }
    }
    
    private func setupNotifications() {
        NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] notification in
            if let controller = notification.object as? GCController {
                self?.handleControllerConnected(controller)
            }
        }
        
        NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            self?.state.isConnected = false
            self?.state.controllerName = ""
            self?.state.log("🎮 Controller disconnected")
            self?.keyboard.releaseAll()
        }
    }
    
    private func handleControllerConnected(_ controller: GCController) {
        state.isConnected = true
        state.controllerName = controller.vendorName ?? "Xbox Controller"
        state.log("🎮 Connected: \(state.controllerName)")
        
        guard let gamepad = controller.extendedGamepad else { return }
        
        gamepad.buttonA.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("A", pressed: p) }
        gamepad.buttonB.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("B", pressed: p) }
        gamepad.buttonX.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("X", pressed: p) }
        gamepad.buttonY.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("Y", pressed: p) }
        gamepad.leftShoulder.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("LB", pressed: p) }
        gamepad.rightShoulder.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("RB", pressed: p) }
        gamepad.leftTrigger.valueChangedHandler = { [weak self] _, v, _ in self?.handleTrigger("LT", value: v) }
        gamepad.rightTrigger.valueChangedHandler = { [weak self] _, v, _ in self?.handleTrigger("RT", value: v) }
        gamepad.leftThumbstick.valueChangedHandler = { [weak self] _, x, y in self?.handleStick("left", x: x, y: y) }
        gamepad.rightThumbstick.valueChangedHandler = { [weak self] _, x, y in self?.handleStick("right", x: x, y: y) }
        gamepad.leftThumbstickButton?.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("LS", pressed: p) }
        gamepad.rightThumbstickButton?.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("RS", pressed: p) }
        gamepad.dpad.up.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("DpadUp", pressed: p) }
        gamepad.dpad.down.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("DpadDown", pressed: p) }
        gamepad.dpad.left.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("DpadLeft", pressed: p) }
        gamepad.dpad.right.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("DpadRight", pressed: p) }
        gamepad.buttonMenu.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("Menu", pressed: p) }
        gamepad.buttonOptions?.pressedChangedHandler = { [weak self] _, _, p in self?.handleButton("Options", pressed: p) }
    }
    
    private func handleButton(_ name: String, pressed: Bool) {
        DispatchQueue.main.async {
            self.state.lastInput = "\(name) \(pressed ? "▼" : "▲")"
        }
        
        guard state.isMappingActive else { return }
        
        if let key = state.getKey(for: name) {
            if pressed {
                state.log("⌨️ \(name) → \(key)")
                keyboard.press(key)
            } else {
                keyboard.release(key)
            }
        }
    }
    
    private func handleTrigger(_ name: String, value: Float) {
        let pressed = value > triggerThreshold
        if triggerState[name] != pressed {
            triggerState[name] = pressed
            handleButton(name, pressed: pressed)
        }
    }
    
    private func handleStick(_ stick: String, x: Float, y: Float) {
        let absX = abs(x)
        let absY = abs(y)
        
        var newUp = false, newDown = false, newLeft = false, newRight = false
        
        if absX > stickDeadzone || absY > stickDeadzone {
            if absY > absX {
                newUp = y > stickDeadzone
                newDown = y < -stickDeadzone
            } else {
                newLeft = x < -stickDeadzone
                newRight = x > stickDeadzone
            }
        }
        
        if stick == "left" {
            if leftStickState["up"] != newUp { leftStickState["up"] = newUp; handleButton("LeftStickUp", pressed: newUp) }
            if leftStickState["down"] != newDown { leftStickState["down"] = newDown; handleButton("LeftStickDown", pressed: newDown) }
            if leftStickState["left"] != newLeft { leftStickState["left"] = newLeft; handleButton("LeftStickLeft", pressed: newLeft) }
            if leftStickState["right"] != newRight { leftStickState["right"] = newRight; handleButton("LeftStickRight", pressed: newRight) }
        } else {
            if rightStickState["up"] != newUp { rightStickState["up"] = newUp; handleButton("RightStickUp", pressed: newUp) }
            if rightStickState["down"] != newDown { rightStickState["down"] = newDown; handleButton("RightStickDown", pressed: newDown) }
            if rightStickState["left"] != newLeft { rightStickState["left"] = newLeft; handleButton("RightStickLeft", pressed: newLeft) }
            if rightStickState["right"] != newRight { rightStickState["right"] = newRight; handleButton("RightStickRight", pressed: newRight) }
        }
    }
    
    func toggleMapping() {
        state.isMappingActive.toggle()
        if !state.isMappingActive { keyboard.releaseAll() }
        state.log(state.isMappingActive ? "🟢 Mapping ON" : "🔴 Mapping OFF")
    }
}

// MARK: - Key Capture Button

struct KeyCaptureButton: View {
    let label: String
    let inputId: String
    @ObservedObject var state: AppState
    
    var isCapturing: Bool { state.capturingFor == inputId }
    var currentKey: String { state.getMapping(inputId) }
    
    var body: some View {
        HStack {
            Text(label)
                .frame(width: 70, alignment: .leading)
            
            Button(action: {
                if isCapturing {
                    state.capturingFor = nil
                } else {
                    state.capturingFor = inputId
                    // Ensure window has focus
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.keyWindow?.makeFirstResponder(nil)
                }
            }) {
                Text(isCapturing ? "Press key..." : (currentKey.isEmpty ? "—" : currentKey))
                    .frame(width: 80)
                    .padding(.vertical, 6)
                    .background(isCapturing ? Color.blue : Color(.textBackgroundColor))
                    .foregroundColor(isCapturing ? .white : .primary)
                    .cornerRadius(6)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Main View

struct MainView: View {
    @ObservedObject var state: AppState
    @ObservedObject var controller: ControllerManager
    
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Circle()
                    .fill(state.isConnected ? Color.green : Color.red)
                    .frame(width: 12, height: 12)
                Text(state.isConnected ? state.controllerName : "No Controller")
                    .foregroundColor(.secondary)
            }
            
            Button(action: { controller.toggleMapping() }) {
                HStack {
                    Image(systemName: state.isMappingActive ? "stop.fill" : "play.fill")
                    Text(state.isMappingActive ? "STOP" : "START")
                        .fontWeight(.bold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(state.isMappingActive ? Color.red : Color.blue)
                .foregroundColor(.white)
                .cornerRadius(10)
            }
            .buttonStyle(.plain)
            
            if !state.lastInput.isEmpty {
                Text("Last: \(state.lastInput)")
                    .font(.headline)
            }
            
            Divider()
            
            VStack(alignment: .leading) {
                Text("Log").font(.headline)
                
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(state.logs.enumerated()), id: \.offset) { index, log in
                                Text(log)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .id(index)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onChange(of: state.logs.count) { _ in
                        if let last = state.logs.indices.last { proxy.scrollTo(last) }
                    }
                }
                .frame(height: 200)
                .background(Color(.textBackgroundColor).opacity(0.3))
                .cornerRadius(8)
            }
        }
        .padding()
    }
}

// MARK: - Config View

struct ConfigView: View {
    @ObservedObject var state: AppState
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(state.capturingFor != nil ? "⌨️ Press a key..." : "Click a button, then press a key")
                    .font(.caption)
                    .foregroundColor(state.capturingFor != nil ? .blue : .secondary)
                
                GroupBox("Face Buttons") {
                    VStack(alignment: .leading, spacing: 6) {
                        KeyCaptureButton(label: "A", inputId: "buttons.A", state: state)
                        KeyCaptureButton(label: "B", inputId: "buttons.B", state: state)
                        KeyCaptureButton(label: "X", inputId: "buttons.X", state: state)
                        KeyCaptureButton(label: "Y", inputId: "buttons.Y", state: state)
                    }
                }
                
                GroupBox("Shoulders & Triggers") {
                    VStack(alignment: .leading, spacing: 6) {
                        KeyCaptureButton(label: "LB", inputId: "buttons.LB", state: state)
                        KeyCaptureButton(label: "RB", inputId: "buttons.RB", state: state)
                        KeyCaptureButton(label: "LT", inputId: "triggers.LT", state: state)
                        KeyCaptureButton(label: "RT", inputId: "triggers.RT", state: state)
                    }
                }
                
                GroupBox("Left Stick") {
                    VStack(alignment: .leading, spacing: 6) {
                        KeyCaptureButton(label: "Up", inputId: "leftStick.up", state: state)
                        KeyCaptureButton(label: "Down", inputId: "leftStick.down", state: state)
                        KeyCaptureButton(label: "Left", inputId: "leftStick.left", state: state)
                        KeyCaptureButton(label: "Right", inputId: "leftStick.right", state: state)
                    }
                }
                
                GroupBox("Right Stick") {
                    VStack(alignment: .leading, spacing: 6) {
                        KeyCaptureButton(label: "Up", inputId: "rightStick.up", state: state)
                        KeyCaptureButton(label: "Down", inputId: "rightStick.down", state: state)
                        KeyCaptureButton(label: "Left", inputId: "rightStick.left", state: state)
                        KeyCaptureButton(label: "Right", inputId: "rightStick.right", state: state)
                    }
                }
                
                GroupBox("D-Pad") {
                    VStack(alignment: .leading, spacing: 6) {
                        KeyCaptureButton(label: "Up", inputId: "dpad.up", state: state)
                        KeyCaptureButton(label: "Down", inputId: "dpad.down", state: state)
                        KeyCaptureButton(label: "Left", inputId: "dpad.left", state: state)
                        KeyCaptureButton(label: "Right", inputId: "dpad.right", state: state)
                    }
                }
                
                GroupBox("Other") {
                    VStack(alignment: .leading, spacing: 6) {
                        KeyCaptureButton(label: "Menu", inputId: "buttons.Menu", state: state)
                        KeyCaptureButton(label: "Options", inputId: "buttons.Options", state: state)
                        KeyCaptureButton(label: "LS Click", inputId: "buttons.LS", state: state)
                        KeyCaptureButton(label: "RS Click", inputId: "buttons.RS", state: state)
                    }
                }
                
                HStack {
                    Button("Save") { state.save() }
                        .buttonStyle(.borderedProminent)
                    
                    Button("Reset") { state.resetToDefaults() }
                        .buttonStyle(.bordered)
                }
                .padding(.top, 8)
            }
            .padding()
        }
    }
}

// MARK: - Content View

struct ContentView: View {
    @ObservedObject var state: AppState
    @ObservedObject var controller: ControllerManager
    @State private var selectedTab = 0
    @State private var eventMonitor: Any?
    
    var body: some View {
        VStack(spacing: 0) {
            Text("🎮 Map Controller")
                .font(.title)
                .fontWeight(.bold)
                .padding(.top)
            
            Picker("", selection: $selectedTab) {
                Text("Main").tag(0)
                Text("Config").tag(1)
            }
            .pickerStyle(.segmented)
            .padding()
            
            if selectedTab == 0 {
                MainView(state: state, controller: controller)
            } else {
                ConfigView(state: state)
            }
        }
        .frame(width: 400, height: 600)
        .onAppear {
            // Make window always on top
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                if let window = NSApp.windows.first {
                    window.level = .floating
                    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                }
            }
            
            // Local key monitor (when focused)
            eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if let capturingFor = self.state.capturingFor {
                    if let keyName = keyCodeToName[event.keyCode] {
                        self.state.setMapping(capturingFor, key: keyName)
                    }
                    self.state.capturingFor = nil
                    return nil
                }
                return event
            }
            
            // Global key monitor (when NOT focused)
            NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
                if let capturingFor = self.state.capturingFor {
                    if let keyName = keyCodeToName[event.keyCode] {
                        DispatchQueue.main.async {
                            self.state.setMapping(capturingFor, key: keyName)
                            self.state.capturingFor = nil
                        }
                    }
                }
            }
            
            // Global mouse button monitor
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { event in
                if let capturingFor = self.state.capturingFor {
                    let mouseName: String
                    switch event.type {
                    case .leftMouseDown: mouseName = "mouse1"
                    case .rightMouseDown: mouseName = "mouse2"
                    case .otherMouseDown: mouseName = "mouse3"
                    default: return
                    }
                    DispatchQueue.main.async {
                        self.state.setMapping(capturingFor, key: mouseName)
                        self.state.capturingFor = nil
                    }
                }
            }
        }
        .onDisappear {
            if let monitor = eventMonitor {
                NSEvent.removeMonitor(monitor)
            }
        }
    }
}

// MARK: - App Entry Point

@main
struct MapControllerApp: App {
    @StateObject private var state = AppState()
    @StateObject private var controller: ControllerManager
    
    init() {
        let appState = AppState()
        _state = StateObject(wrappedValue: appState)
        _controller = StateObject(wrappedValue: ControllerManager(state: appState))
        
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView(state: state, controller: controller)
        }
        .windowResizability(.contentSize)
    }
}
