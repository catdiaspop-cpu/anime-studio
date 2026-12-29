import MetalKit
import UIKit

final class GameViewController: UIViewController, UIGestureRecognizerDelegate {
    private var renderer: Renderer?
    private var hudView: HUDView!

    // Joystick
    private let joyBase = UIView()
    private let joyKnob = UIView()
    private var joystickTouch: UITouch?
    private var joystickBaseCenter: CGPoint = .zero
    private let joyRadius: CGFloat = 55

    // Buttons
    private var attackButton: UIButton!
    private var abilityButton: UIButton!
    private var cycleButton: UIButton!
    private var jumpButton: UIButton!
    private var dashButton: UIButton!
    private var adminButton: UIButton!
    private var constructButton: UIButton!
    private var aimButton: UIButton!
    private var crosshairLabel: UILabel!
    private let abilityNameLabel = UILabel()

    private var adminPanel: AdminPanelView?
    private var constructorPanel: AbilityConstructorView?
    private var hubView: HubView!
    private var hubButton: UIButton!
    private var horrorOverlay: UIView!
    private var horrorGradient: CAGradientLayer!

    private enum AbilityChoice {
        case fire
        case anchor
        case spear
        case rain
        case wave
        case burst
        case fan
        case shield
        case nova
        case custom(Int)
    }
    private var abilityChoices: [AbilityChoice] = [.fire, .anchor, .spear]
    private var abilityIndex: Int = 0
    private var lastCustomsCount: Int = -1
    private var lastCustomsSignature: String = ""
    private var restoredAbilityIndex: Bool = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.isMultipleTouchEnabled = true
        guard let device = MTLCreateSystemDefaultDevice() else {
            view.backgroundColor = .black
            return
        }

        let metalView = MTKView(frame: view.bounds, device: device)
        metalView.autoresizingMask = UIView.AutoresizingMask([.flexibleWidth, .flexibleHeight])
        metalView.clearColor = MTLClearColor(red: 0.55, green: 0.75, blue: 0.95, alpha: 1.0)
        metalView.preferredFramesPerSecond = 60
        metalView.isMultipleTouchEnabled = true

        let renderer = Renderer(device: device)
        metalView.delegate = renderer
        self.renderer = renderer
        view.addSubview(metalView)

        // Camera pan (right side of the screen only)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        metalView.addGestureRecognizer(pan)

        // HUD
        hudView = HUDView(frame: view.bounds)
        hudView.autoresizingMask = UIView.AutoresizingMask([.flexibleWidth, .flexibleHeight])
        hudView.isUserInteractionEnabled = false
        view.addSubview(hudView)
        horrorOverlay = UIView(frame: view.bounds)
        horrorOverlay.autoresizingMask = UIView.AutoresizingMask([.flexibleWidth, .flexibleHeight])
        horrorOverlay.isUserInteractionEnabled = false
        horrorOverlay.isHidden = true
        horrorGradient = CAGradientLayer()
        horrorGradient.type = .radial
        horrorGradient.startPoint = CGPoint(x: 0.5, y: 0.5)
        horrorGradient.endPoint = CGPoint(x: 1.05, y: 1.05)
        horrorGradient.colors = [
            UIColor.clear.cgColor,
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.55).cgColor,
            UIColor.black.withAlphaComponent(0.92).cgColor
        ]
        horrorGradient.locations = [NSNumber(value: 0.0), NSNumber(value: 0.45), NSNumber(value: 0.75), NSNumber(value: 1.0)]
        horrorGradient.frame = view.bounds
        horrorOverlay.layer.addSublayer(horrorGradient)
        view.insertSubview(horrorOverlay, belowSubview: hudView)

        // Joystick visuals
        joyBase.backgroundColor = UIColor(white: 1, alpha: 0.10)
        joyBase.layer.cornerRadius = 60
        joyBase.layer.borderWidth = 2
        joyBase.layer.borderColor = UIColor.white.withAlphaComponent(0.4).cgColor
        joyBase.frame = CGRect(x: 0, y: 0, width: 120, height: 120)
        joyBase.isUserInteractionEnabled = false
        view.addSubview(joyBase)

        joyKnob.backgroundColor = UIColor(white: 1, alpha: 0.35)
        joyKnob.layer.cornerRadius = 26
        joyKnob.frame = CGRect(x: 0, y: 0, width: 52, height: 52)
        joyKnob.isUserInteractionEnabled = false
        view.addSubview(joyKnob)

        // Action buttons
        attackButton = makeRoundButton(title: "⚔️", size: 74)
        attackButton.addTarget(self, action: #selector(pressAttack), for: .touchUpInside)
        view.addSubview(attackButton)

        abilityButton = makeRoundButton(title: "🔥", size: 66)
        abilityButton.addTarget(self, action: #selector(pressAbility), for: .touchUpInside)
        abilityButton.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(editCurrentAbility(_:))))
        view.addSubview(abilityButton)

        cycleButton = makeRoundButton(title: "🔄", size: 40)
        cycleButton.addTarget(self, action: #selector(cycleAbility), for: .touchUpInside)
        view.addSubview(cycleButton)

        jumpButton = makeRoundButton(title: "⬆", size: 58)
        jumpButton.addTarget(self, action: #selector(pressJump), for: .touchUpInside)
        view.addSubview(jumpButton)

        dashButton = makeRoundButton(title: "💨", size: 58)
        dashButton.addTarget(self, action: #selector(pressDash), for: .touchUpInside)
        view.addSubview(dashButton)

        aimButton = makeRoundButton(title: "🎯", size: 54)
        aimButton.addTarget(self, action: #selector(toggleAim), for: .touchUpInside)
        view.addSubview(aimButton)

        crosshairLabel = UILabel()
        crosshairLabel.text = "●"
        crosshairLabel.font = UIFont.boldSystemFont(ofSize: 17)
        crosshairLabel.textColor = UIColor.white.withAlphaComponent(0.9)
        crosshairLabel.shadowColor = UIColor.black.withAlphaComponent(0.65)
        crosshairLabel.shadowOffset = CGSize(width: 1, height: 1)
        crosshairLabel.textAlignment = .center
        crosshairLabel.isHidden = true
        crosshairLabel.isUserInteractionEnabled = false
        view.addSubview(crosshairLabel)

        abilityNameLabel.textColor = .white
        abilityNameLabel.font = UIFont.boldSystemFont(ofSize: 12)
        abilityNameLabel.textAlignment = .right
        abilityNameLabel.shadowColor = UIColor.black.withAlphaComponent(0.7)
        abilityNameLabel.shadowOffset = CGSize(width: 1, height: 1)
        view.addSubview(abilityNameLabel)

        adminButton = makePillButton(title: "⚙ АДМИН")
        adminButton.addTarget(self, action: #selector(toggleAdmin), for: .touchUpInside)
        view.addSubview(adminButton)

        constructButton = makePillButton(title: "✨ СВОЯ СИЛА")
        constructButton.addTarget(self, action: #selector(toggleConstructor), for: .touchUpInside)
        view.addSubview(constructButton)

        hubButton = makePillButton(title: "🏠 ХАБ")
        hubButton.addTarget(self, action: #selector(toggleHub), for: .touchUpInside)
        view.addSubview(hubButton)

        refreshAbilities()
        hubView = HubView()
        hubView.frame = view.bounds
        hubView.autoresizingMask = UIView.AutoresizingMask([.flexibleWidth, .flexibleHeight])
        hubView.onSelect = { [weak self] mode in
            self?.enterMode(mode)
        }
        hubView.onCancel = { [weak self] in
            guard let self = self else { return }
            self.resetJoystick()
            self.hubView?.removeFromSuperview()
            self.renderer?.game.isPaused = false
        }
        view.addSubview(hubView)
        renderer?.game.isPaused = true
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.resetJoystick()
        }

        Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            guard let self = self, let game = self.renderer?.game else { return }
            if let joy = self.joystickTouch, joy.phase == .ended || joy.phase == .cancelled {
                self.resetJoystick()
            }
            self.hudView.update(
                stats: game.stats,
                hp: game.hp,
                maxHp: game.maxPlayerHp(),
                quest: game.questDescription(),
                hurt: min(1, game.hurtFlash * 3)
            )
            let dread = game.mode == .horror || (game.mode == .survival && game.survivalCycle.isNight)
            self.horrorOverlay?.isHidden = !dread
            if game.mode == .horror {
                self.horrorOverlay?.alpha = CGFloat(0.88 + 0.08 * sin(game.elapsed * 13) * sin(game.elapsed * 7.3))
            } else if dread {
                self.horrorOverlay?.alpha = 0.75
            }
            if game.mode == .flight || game.mode == .race {
                self.abilityButton.setTitle(game.jetMounted ? "🔫" : "✈️", for: .normal)
            } else if game.mode == .build || game.mode == .survival {
                self.abilityButton.setTitle("🧱", for: .normal)
            }
            self.aimButton.backgroundColor = game.aimMode ? UIColor(red: 0.2, green: 0.7, blue: 0.9, alpha: 0.55) : UIColor(white: 1, alpha: 0.16)
            self.crosshairLabel.isHidden = !game.aimMode
            self.abilityButton.alpha = game.castCooldown > 0 ? 0.55 : 1
            self.dashButton.alpha = game.dashCooldown > 0 ? 0.55 : 1
            let sig = self.customsSignature()
            if sig != self.lastCustomsSignature {
                self.refreshAbilities()
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width
        let h = view.bounds.height
        let safeTop = view.safeAreaInsets.top

        attackButton.center = CGPoint(x: w - 64, y: h - 124)
        abilityButton.center = CGPoint(x: w - 64, y: h - 214)
        cycleButton.center = CGPoint(x: w - 64, y: h - 272)
        jumpButton.center = CGPoint(x: w - 148, y: h - 76)
        dashButton.center = CGPoint(x: w - 148, y: h - 164)
        aimButton.center = CGPoint(x: w - 148, y: h - 252)
        crosshairLabel.frame = CGRect(x: w / 2 - 10, y: h / 2 - 10, width: 20, height: 20)
        abilityNameLabel.frame = CGRect(x: w - 220, y: h - 306, width: 150, height: 18)

        adminButton.frame = CGRect(x: w - 118, y: safeTop + 10, width: 104, height: 34)
        hubButton.frame = CGRect(x: 14, y: safeTop + 10, width: 96, height: 34)
        horrorGradient?.frame = view.bounds
        constructButton.frame = CGRect(x: w - 142, y: safeTop + 52, width: 128, height: 34)

        if joystickTouch == nil {
            positionJoystickDefault()
        }
    }

    // MARK: Joystick

    private func defaultJoyCenter() -> CGPoint {
        CGPoint(x: 92, y: view.bounds.height - 120)
    }

    private func positionJoystickDefault() {
        let center = defaultJoyCenter()
        joystickBaseCenter = center
        joyBase.center = center
        joyKnob.center = center
        joyBase.alpha = 0.35
        joyKnob.alpha = 0.5
    }

    private func resetJoystick() {
        joystickTouch = nil
        renderer?.input.stickX = 0
        renderer?.input.stickY = 0
        positionJoystickDefault()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let active = joystickTouch, active.phase == .ended || active.phase == .cancelled {
            resetJoystick()
        }
        guard joystickTouch == nil,
              let touch = touches.first(where: { $0.location(in: view).x < view.bounds.width * 0.55 }) else { return }
        let loc = touch.location(in: view)
        guard loc.x < view.bounds.width * 0.55 else { return }
        joystickTouch = touch
        joystickBaseCenter = loc
        joyBase.center = loc
        joyKnob.center = loc
        joyBase.alpha = 0.85
        joyKnob.alpha = 0.95
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let active = joystickTouch else { return }
        if active.phase == .ended || active.phase == .cancelled {
            resetJoystick()
            return
        }
        guard touches.contains(active) else { return }
        let loc = active.location(in: view)
        var dx = loc.x - joystickBaseCenter.x
        var dy = loc.y - joystickBaseCenter.y
        let len = sqrt(dx * dx + dy * dy)
        if len > joyRadius {
            dx = dx / len * joyRadius
            dy = dy / len * joyRadius
        }
        joyKnob.center = CGPoint(x: joystickBaseCenter.x + dx, y: joystickBaseCenter.y + dy)
        renderer?.input.stickX = Float(dx / joyRadius)
        renderer?.input.stickY = Float(dy / joyRadius)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let active = joystickTouch, touches.contains(active) || active.phase == .ended || active.phase == .cancelled {
            resetJoystick()
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let active = joystickTouch, touches.contains(active) || active.phase == .ended || active.phase == .cancelled {
            resetJoystick()
        }
    }

    // MARK: Camera

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: view)
        renderer?.input.cameraDX += Float(translation.x)
        renderer?.input.cameraDY += Float(translation.y)
        gesture.setTranslation(.zero, in: view)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let loc = touch.location(in: view)
        return loc.x > view.bounds.width * 0.45
    }

    // MARK: Buttons

    private func makeRoundButton(title: String, size: CGFloat) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: size * 0.42, weight: .bold)
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = UIColor(white: 1, alpha: 0.16)
        button.layer.cornerRadius = size / 2
        button.layer.borderWidth = 1.5
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.55).cgColor
        button.frame = CGRect(x: 0, y: 0, width: size, height: size)
        return button
    }

    private func makePillButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 13)
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = UIColor(white: 0, alpha: 0.35)
        button.layer.cornerRadius = 17
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.4).cgColor
        return button
    }

    @objc private func pressAttack() {
        renderer?.input.attackQueued = true
    }

    @objc private func pressJump() {
        renderer?.input.jumpQueued = true
    }

    @objc private func pressDash() {
        if let game = renderer?.game, (game.mode == .flight || game.mode == .race) && game.jetMounted {
            game.dismountJet()
        } else {
            renderer?.game.tryDash()
        }
    }

    @objc private func cycleAbility() {
        if let game = renderer?.game, game.mode == .build || game.mode == .survival {
            game.cycleBuildBlock()
            abilityNameLabel.text = "\(game.buildBlockType + 1)/5 · \(game.buildBlockName())"
            return
        }
        if abilityChoices.isEmpty { return }
        abilityIndex = (abilityIndex + 1) % abilityChoices.count
        UserDefaults.standard.set(abilityIndex, forKey: "fruitsea_ability_index_v1")
        updateAbilityButton()
    }

    @objc private func pressAbility() {
        if let game = renderer?.game, game.mode == .flight || game.mode == .race || game.mode == .build || game.mode == .survival {
            game.primaryAction()
            return
        }
        guard let game = renderer?.game, abilityChoices.indices.contains(abilityIndex) else { return }
        switch abilityChoices[abilityIndex] {
        case .fire:
            game.castFireball()
        case .anchor:
            game.castAnchorDefault()
        case .spear:
            game.castSpearDefault()
        case .rain:
            game.castRainDefault()
        case .wave:
            game.castWaveDefault()
        case .burst:
            game.castBurstDefault()
        case .fan:
            game.castFanDefault()
        case .shield:
            game.castShieldDefault()
        case .nova:
            game.castNovaDefault()
        case .custom(let i):
            if game.customs.indices.contains(i) {
                game.castCustom(game.customs[i])
            }
        }
    }

    private func refreshAbilities() {
        var choices: [AbilityChoice] = [.fire, .anchor, .spear, .rain, .wave, .burst, .fan, .shield, .nova]
        if let game = renderer?.game {
            for i in game.customs.indices {
                choices.append(.custom(i))
            }
        }
        abilityChoices = choices
        if !restoredAbilityIndex {
            restoredAbilityIndex = true
            let saved = UserDefaults.standard.integer(forKey: "fruitsea_ability_index_v1")
            if choices.indices.contains(saved) {
                abilityIndex = saved
            }
        } else if abilityIndex >= choices.count {
            abilityIndex = 0
        }
        lastCustomsCount = renderer?.game.customs.count ?? 0
        lastCustomsSignature = customsSignature()
        updateAbilityButton()
    }

    private func updateAbilityButton() {
        guard abilityChoices.indices.contains(abilityIndex) else { return }
        switch abilityChoices[abilityIndex] {
        case .fire:
            abilityButton.setTitle("🔥", for: .normal)
            abilityNameLabel.text = "Огненный шар"
        case .anchor:
            abilityButton.setTitle("⚓", for: .normal)
            abilityNameLabel.text = "Якорь"
        case .spear:
            abilityButton.setTitle("🚀", for: .normal)
            abilityNameLabel.text = "Копьё-ракета"
        case .rain:
            abilityButton.setTitle("🌧️", for: .normal)
            abilityNameLabel.text = "Дождь снарядов"
        case .wave:
            abilityButton.setTitle("🌊", for: .normal)
            abilityNameLabel.text = "Наземная волна"
        case .burst:
            abilityButton.setTitle("💥", for: .normal)
            abilityNameLabel.text = "Рывок + лечение"
        case .fan:
            abilityButton.setTitle("✳️", for: .normal)
            abilityNameLabel.text = "Веер снарядов"
        case .shield:
            abilityButton.setTitle("🛡️", for: .normal)
            abilityNameLabel.text = "Щит"
        case .nova:
            abilityButton.setTitle("❄️", for: .normal)
            abilityNameLabel.text = "Ледяная нова"
        case .custom(let i):
            abilityButton.setTitle("✨", for: .normal)
            if let game = renderer?.game, game.customs.indices.contains(i) {
                abilityNameLabel.text = game.customs[i].name
            } else {
                abilityNameLabel.text = "Своя сила"
            }
        }
        if abilityChoices.count > 1 {
            abilityNameLabel.text = "\(abilityIndex + 1)/\(abilityChoices.count) · " + (abilityNameLabel.text ?? "")
        }
    }

    @objc private func toggleAim() {
        renderer?.game.toggleAimMode()
    }

    // MARK: Hub

    private func enterMode(_ mode: GameMode) {
        guard let game = renderer?.game else { return }
        resetJoystick()
        game.setMode(mode)
        game.isPaused = false
        hubView?.removeFromSuperview()
        refreshAbilities()
        if mode == .build || mode == .survival {
            abilityNameLabel.text = "\(game.buildBlockType + 1)/5 · \(game.buildBlockName())"
        } else if mode == .flight {
            abilityNameLabel.text = "Истребитель"
        } else if mode == .race {
            abilityNameLabel.text = "Гонка 🏁"
        }
    }

    @objc private func toggleHub() {
        guard let game = renderer?.game else { return }
        if hubView?.superview != nil {
            hubView?.removeFromSuperview()
            game.isPaused = false
        } else {
            resetJoystick()
            game.isPaused = true
            game.aimMode = false
            game.aimPoint = nil
            view.addSubview(hubView)
        }
    }

    // MARK: Panels

    @objc private func toggleAdmin() {
        if let panel = adminPanel {
            panel.removeFromSuperview()
            adminPanel = nil
        } else if let game = renderer?.game {
            resetJoystick()
            let panel = AdminPanelView(game: game)
            panel.frame = view.bounds
            panel.autoresizingMask = UIView.AutoresizingMask([.flexibleWidth, .flexibleHeight])
            view.addSubview(panel)
            adminPanel = panel
        }
    }

    @objc private func toggleConstructor() {
        if let panel = constructorPanel {
            panel.removeFromSuperview()
            constructorPanel = nil
        } else {
            presentConstructor(editIndex: nil)
        }
    }

    @objc private func editCurrentAbility(_ gesture: UILongPressGestureRecognizer) {
        if let game = renderer?.game, game.mode == .flight || game.mode == .race || game.mode == .build || game.mode == .survival { return }
        guard gesture.state == .began, constructorPanel == nil else { return }
        presentConstructor(editIndex: currentCustomIndex())
    }

    private func currentCustomIndex() -> Int? {
        guard abilityChoices.indices.contains(abilityIndex) else { return nil }
        if case .custom(let i) = abilityChoices[abilityIndex] {
            return i
        }
        return nil
    }

    private func presentConstructor(editIndex: Int?) {
        guard let game = renderer?.game else { return }
        resetJoystick()
        let panel = AbilityConstructorView(game: game)
        panel.frame = view.bounds
        panel.autoresizingMask = UIView.AutoresizingMask([.flexibleWidth, .flexibleHeight])
        panel.onSaved = { [weak self] savedIndex in
            guard let self = self else { return }
            self.refreshAbilities()
            if let savedIndex = savedIndex {
                self.selectCustom(at: savedIndex)
            }
        }
        view.addSubview(panel)
        constructorPanel = panel
        if let editIndex = editIndex {
            panel.showAbility(at: editIndex)
        }
    }

    private func selectCustom(at customIndex: Int) {
        for (pos, choice) in abilityChoices.enumerated() {
            if case .custom(let i) = choice, i == customIndex {
                abilityIndex = pos
                UserDefaults.standard.set(abilityIndex, forKey: "fruitsea_ability_index_v1")
                updateAbilityButton()
                break
            }
        }
    }

    private func customsSignature() -> String {
        guard let game = renderer?.game else { return "" }
        return game.customs.map { "\($0.name)|\($0.element)|\($0.size)|\($0.blocks.count)" }.joined(separator: "/")
    }
}
