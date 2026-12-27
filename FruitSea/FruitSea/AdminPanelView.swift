import UIKit

final class AdminPanelView: UIView {
    private let game: Game
    private let card = UIView()
    private let scroll = UIScrollView()
    private var godSwitch: UISwitch!
    private var speedSwitch: UISwitch!
    private var damageSwitch: UISwitch!

    private struct Row {
        var slider: UISlider
        var valueLabel: UILabel
        var format: (Float) -> String
        var get: () -> Float
    }
    private var rows: [Row] = []

    init(game: Game) {
        self.game = game
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = UIColor.black.withAlphaComponent(0.6)
        card.backgroundColor = UIColor(red: 0.09, green: 0.10, blue: 0.14, alpha: 1)
        card.layer.cornerRadius = 16
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        addSubview(card)

        let title = UILabel()
        title.text = "⚙️ АДМИН-ПАНЕЛЬ"
        title.textColor = .white
        title.font = UIFont.boldSystemFont(ofSize: 18)
        title.frame = CGRect(x: 16, y: 12, width: 260, height: 26)
        card.addSubview(title)

        let closeButton = UIButton(type: .system)
        closeButton.setTitle("✕", for: .normal)
        closeButton.setTitleColor(.white, for: .normal)
        closeButton.titleLabel?.font = UIFont.boldSystemFont(ofSize: 18)
        closeButton.addAction(UIAction { [weak self] _ in
            self?.removeFromSuperview()
        }, for: .touchUpInside)
        closeButton.frame = CGRect(x: 296, y: 8, width: 36, height: 36)
        card.addSubview(closeButton)

        scroll.frame = CGRect(x: 0, y: 48, width: 340, height: 540)
        card.addSubview(scroll)
        let content = UIView()
        content.frame = CGRect(x: 0, y: 0, width: 340, height: 800)
        scroll.addSubview(content)

        var y: CGFloat = 8
        addSectionTitle("Статы", y: &y, in: content)
        addSliderRow(title: "Уровень", minV: 1, maxV: 100, y: &y, in: content,
                     format: { "\(Int($0))" },
                     get: { [weak self] in Float(self?.game.stats.level ?? 1) },
                     apply: { [weak self] v in
                         guard let self = self else { return }
                         self.game.stats.level = max(1, Int(v))
                         self.game.hp = min(self.game.hp, self.game.maxPlayerHp())
                         self.game.normalizeXP()
                         self.game.saveAll()
                     })
        addSliderRow(title: "Опыт (XP)", minV: 0, maxV: 1000, y: &y, in: content,
                     format: { "\(Int($0))" },
                     get: { [weak self] in Float(self?.game.stats.xp ?? 0) },
                     apply: { [weak self] v in
                         guard let self = self else { return }
                         self.game.stats.xp = max(0, Int(v))
                         self.game.normalizeXP()
                         self.game.saveAll()
                     })
        addSliderRow(title: "Деньги 🪙", minV: 0, maxV: 100000, y: &y, in: content,
                     format: { "\(Int($0))" },
                     get: { [weak self] in Float(self?.game.stats.money ?? 0) },
                     apply: { [weak self] v in
                         guard let self = self else { return }
                         self.game.stats.money = max(0, Int(v))
                         self.game.saveAll()
                     })
        addSliderRow(title: "Гемы 💎", minV: 0, maxV: 10000, y: &y, in: content,
                     format: { "\(Int($0))" },
                     get: { [weak self] in Float(self?.game.stats.gems ?? 0) },
                     apply: { [weak self] v in
                         guard let self = self else { return }
                         self.game.stats.gems = max(0, Int(v))
                         self.game.saveAll()
                     })
        addSliderRow(title: "Мастерство", minV: 0, maxV: 1000, y: &y, in: content,
                     format: { "\(Int($0))" },
                     get: { [weak self] in Float(self?.game.stats.mastery ?? 0) },
                     apply: { [weak self] v in
                         guard let self = self else { return }
                         self.game.stats.mastery = max(0, Int(v))
                         self.game.saveAll()
                     })

        addSectionTitle("Действия", y: &y, in: content)
        addButton(title: "+1000 🪙", y: &y, in: content) { [weak self] in
            guard let self = self else { return }
            self.game.stats.money += 1000
            self.game.saveAll()
            self.refresh()
        }
        addButton(title: "💎 +50 гемов", y: &y, in: content) { [weak self] in
            guard let self = self else { return }
            self.game.stats.gems += 50
            self.game.saveAll()
            self.refresh()
        }
        addButton(title: "МАКС уровень", y: &y, in: content) { [weak self] in
            guard let self = self else { return }
            self.game.stats.level = 100
            self.game.stats.xp = 0
            self.game.hp = self.game.maxPlayerHp()
            self.game.checkQuests()
            self.game.saveAll()
            self.refresh()
        }
        addButton(title: "❤️ Полное здоровье", y: &y, in: content) { [weak self] in
            self?.game.healFull()
        }
        addButton(title: "👹 Спавн врага передо мной", y: &y, in: content) { [weak self] in
            self?.game.spawnEnemyFront()
        }
        addButton(title: "👹 СПАВН БОССА", y: &y, in: content) { [weak self] in
            self?.game.spawnBossFront()
        }
        addButton(title: "🏝️ Телепорт: остров 2", y: &y, in: content) { [weak self] in
            self?.game.teleportIsland2()
        }
        addButton(title: "🏠 Телепорт: дом (остров 1)", y: &y, in: content) { [weak self] in
            self?.game.teleportHome()
        }

        addSectionTitle("Читы", y: &y, in: content)
        godSwitch = addSwitchRow(title: "God Mode (бессмертие)", y: &y, in: content) { [weak self] isOn in
            self?.game.godMode = isOn
        }
        speedSwitch = addSwitchRow(title: "Скорость x2", y: &y, in: content) { [weak self] isOn in
            guard let self = self else { return }
            self.game.speedMultiplier = isOn ? 2 : 1
        }
        damageSwitch = addSwitchRow(title: "Урон x3", y: &y, in: content) { [weak self] isOn in
            guard let self = self else { return }
            self.game.damageMultiplier = isOn ? 3 : 1
        }

        addSectionTitle("Опасное", y: &y, in: content)
        addButton(title: "🗑 СБРОС СЕЙВА", y: &y, in: content, danger: true) { [weak self] in
            guard let self = self else { return }
            self.game.resetAll()
            self.refresh()
        }

        content.frame.size.height = y + 16
        scroll.contentSize = CGSize(width: 340, height: y + 16)
        refresh()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = min(CGFloat(340), bounds.width - 24)
        let h = min(CGFloat(600), bounds.height - 32)
        card.frame = CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
        scroll.frame = CGRect(x: 0, y: 48, width: w, height: h - 48)
    }

    func refresh() {
        for row in rows {
            let value = row.get()
            row.slider.value = value
            row.valueLabel.text = row.format(value)
        }
        godSwitch?.isOn = game.godMode
        speedSwitch?.isOn = game.speedMultiplier > 1.5
        damageSwitch?.isOn = game.damageMultiplier > 1.5
    }

    private func addSectionTitle(_ text: String, y: inout CGFloat, in container: UIView) {
        let label = UILabel()
        label.text = text
        label.textColor = UIColor(white: 1, alpha: 0.55)
        label.font = UIFont.boldSystemFont(ofSize: 13)
        label.frame = CGRect(x: 16, y: y, width: 300, height: 22)
        container.addSubview(label)
        y += 28
    }

    private func addSliderRow(
        title: String,
        minV: Float,
        maxV: Float,
        y: inout CGFloat,
        in container: UIView,
        format: @escaping (Float) -> String,
        get: @escaping () -> Float,
        apply: @escaping (Float) -> Void
    ) {
        let label = UILabel()
        label.text = title
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 14)
        label.frame = CGRect(x: 16, y: y, width: 180, height: 20)
        container.addSubview(label)

        let valueLabel = UILabel()
        valueLabel.textColor = .white
        valueLabel.font = UIFont.boldSystemFont(ofSize: 14)
        valueLabel.textAlignment = .right
        valueLabel.frame = CGRect(x: 216, y: y, width: 108, height: 20)
        container.addSubview(valueLabel)

        let slider = UISlider()
        slider.minimumValue = minV
        slider.maximumValue = maxV
        slider.frame = CGRect(x: 16, y: y + 22, width: 308, height: 28)
        slider.addAction(UIAction { _ in
            apply(slider.value)
            valueLabel.text = format(slider.value)
        }, for: .valueChanged)
        container.addSubview(slider)

        rows.append(Row(slider: slider, valueLabel: valueLabel, format: format, get: get))
        y += 56
    }

    private func addButton(title: String, y: inout CGFloat, in container: UIView, danger: Bool = false, action: @escaping () -> Void) {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 15)
        button.backgroundColor = danger
            ? UIColor(red: 0.65, green: 0.18, blue: 0.18, alpha: 1)
            : UIColor(red: 0.20, green: 0.45, blue: 0.85, alpha: 1)
        button.layer.cornerRadius = 10
        button.frame = CGRect(x: 16, y: y, width: 308, height: 42)
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        container.addSubview(button)
        y += 52
    }

    private func addSwitchRow(title: String, y: inout CGFloat, in container: UIView, action: @escaping (Bool) -> Void) -> UISwitch {
        let label = UILabel()
        label.text = title
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 14)
        label.frame = CGRect(x: 16, y: y + 4, width: 240, height: 24)
        container.addSubview(label)

        let switchView = UISwitch()
        switchView.frame = CGRect(x: 276, y: y, width: 52, height: 32)
        switchView.addAction(UIAction { _ in
            action(switchView.isOn)
        }, for: .valueChanged)
        container.addSubview(switchView)
        y += 40
        return switchView
    }
}
