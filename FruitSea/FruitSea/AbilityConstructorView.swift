import UIKit

/// Универсальный конструктор способностей: блоки (элемент + тип + носитель)
/// собираются в AbilityDef, движок исполняет его по событиям.
final class AbilityConstructorView: UIView {
    var onSaved: (() -> Void)?

    private let game: Game
    private let card = UIView()
    private let scroll = UIScrollView()
    private let nameField = UITextField()
    private let elementSeg = UISegmentedControl(items: ["🔥 Огонь", "❄️ Лёд", "⚡ Молния", "🌑 Тьма"])
    private let kindSeg = UISegmentedControl(items: ["Снаряд", "⚓Якорь", "🚀Копьё", "🌧️Дождь", "🌊Волна", "💥Рывок"])
    private let hintLabel = UILabel()
    private let costLabel = UILabel()
    private var saveButton: UIButton!

    private var damageSlider: UISlider!
    private var damageValue: UILabel!
    private var speedSlider: UISlider!
    private var speedValue: UILabel!
    private var sizeSlider: UISlider!
    private var sizeValue: UILabel!
    private var countSlider: UISlider!
    private var countValue: UILabel!
    private var pierceSlider: UISlider!
    private var pierceValue: UILabel!
    private var homingSlider: UISlider!
    private var homingValue: UILabel!
    private var splitSwitch: UISwitch!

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
        title.text = "✨ КОНСТРУКТОР СПОСОБНОСТЕЙ"
        title.textColor = .white
        title.font = UIFont.boldSystemFont(ofSize: 17)
        title.frame = CGRect(x: 16, y: 12, width: 280, height: 26)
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
        scroll.addSubview(content)

        var y: CGFloat = 8
        nameField.placeholder = "Название силы"
        nameField.text = "Моя сила"
        nameField.textColor = .white
        nameField.backgroundColor = UIColor(white: 1, alpha: 0.12)
        nameField.layer.cornerRadius = 8
        nameField.font = UIFont.systemFont(ofSize: 16)
        nameField.frame = CGRect(x: 16, y: y, width: 308, height: 40)
        content.addSubview(nameField)
        y += 52

        addLabel("Элемент", y: &y, in: content)
        elementSeg.selectedSegmentIndex = 0
        elementSeg.apportionsSegmentWidthsByContent = true
        elementSeg.frame = CGRect(x: 16, y: y, width: 308, height: 34)
        elementSeg.addAction(UIAction { [weak self] _ in self?.updateCost() }, for: .valueChanged)
        content.addSubview(elementSeg)
        y += 46

        addLabel("Тип способности", y: &y, in: content)
        kindSeg.selectedSegmentIndex = 0
        kindSeg.apportionsSegmentWidthsByContent = true
        kindSeg.frame = CGRect(x: 16, y: y, width: 308, height: 34)
        kindSeg.addAction(UIAction { [weak self] _ in
            self?.updateHint()
            self?.updateCost()
        }, for: .valueChanged)
        content.addSubview(kindSeg)
        y += 42

        hintLabel.textColor = UIColor(white: 1, alpha: 0.65)
        hintLabel.font = UIFont.systemFont(ofSize: 13)
        hintLabel.numberOfLines = 2
        hintLabel.frame = CGRect(x: 16, y: y, width: 308, height: 36)
        content.addSubview(hintLabel)
        y += 44

        (damageSlider, damageValue) = addSliderRow(
            title: "Урон", minV: 5, maxV: 80, value: 25, y: &y, in: content,
            format: { "\(Int($0))" }
        )
        (speedSlider, speedValue) = addSliderRow(
            title: "Скорость", minV: 12, maxV: 40, value: 24, y: &y, in: content,
            format: { "\(Int($0))" }
        )
        (sizeSlider, sizeValue) = addSliderRow(
            title: "Размер", minV: 0.6, maxV: 2.2, value: 1, y: &y, in: content,
            format: { String(format: "%.1f", $0) }
        )
        (countSlider, countValue) = addSliderRow(
            title: "Количество", minV: 1, maxV: 5, value: 1, y: &y, in: content,
            format: { "\(Int($0.rounded()))" }
        )

        (pierceSlider, pierceValue) = addSliderRow(
            title: "Пробитие (сквозь врагов)", minV: 0, maxV: 3, value: 0, y: &y, in: content,
            format: { "\(Int($0.rounded()))" }
        )
        (homingSlider, homingValue) = addSliderRow(
            title: "Самонаведение, %", minV: 0, maxV: 100, value: 0, y: &y, in: content,
            format: { "\(Int($0))%" }
        )
        let splitLabel = UILabel()
        splitLabel.text = "Раскалывается при попадании"
        splitLabel.textColor = .white
        splitLabel.font = UIFont.systemFont(ofSize: 14)
        splitLabel.frame = CGRect(x: 16, y: y + 4, width: 260, height: 24)
        content.addSubview(splitLabel)
        splitSwitch = UISwitch()
        splitSwitch.frame = CGRect(x: 276, y: y, width: 52, height: 32)
        splitSwitch.addAction(UIAction { [weak self] _ in self?.updateCost() }, for: .valueChanged)
        content.addSubview(splitSwitch)
        y += 42

        costLabel.font = UIFont.boldSystemFont(ofSize: 14)
        costLabel.frame = CGRect(x: 16, y: y, width: 308, height: 22)
        content.addSubview(costLabel)
        y += 32

        let testButton = makeButton(title: "🧪 ТЕСТ", color: UIColor(red: 0.85, green: 0.55, blue: 0.15, alpha: 1))
        testButton.frame = CGRect(x: 16, y: y, width: 150, height: 46)
        testButton.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.game.castCustom(self.buildDef())
            self.removeFromSuperview()
        }, for: .touchUpInside)
        content.addSubview(testButton)

        saveButton = makeButton(title: "✨ СОХРАНИТЬ", color: UIColor(red: 0.20, green: 0.65, blue: 0.35, alpha: 1))
        saveButton.frame = CGRect(x: 174, y: y, width: 150, height: 46)
        saveButton.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            let def = self.buildDef()
            if let index = self.game.customs.firstIndex(where: { $0.name == def.name }) {
                self.game.customs[index] = def
            } else {
                self.game.customs.append(def)
            }
            self.game.checkQuests()
            self.game.saveAll()
            self.onSaved?()
            self.removeFromSuperview()
        }, for: .touchUpInside)
        content.addSubview(saveButton)
        y += 60

        content.frame = CGRect(x: 0, y: 0, width: 340, height: y + 16)
        scroll.contentSize = CGSize(width: 340, height: y + 16)

        updateHint()
        updateCost()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = min(CGFloat(340), bounds.width - 24)
        let h = min(CGFloat(600), bounds.height - 32)
        card.frame = CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
        scroll.frame = CGRect(x: 0, y: 48, width: w, height: h - 48)
    }

    private func addLabel(_ text: String, y: inout CGFloat, in container: UIView) {
        let label = UILabel()
        label.text = text
        label.textColor = UIColor(white: 1, alpha: 0.55)
        label.font = UIFont.boldSystemFont(ofSize: 13)
        label.frame = CGRect(x: 16, y: y, width: 300, height: 20)
        container.addSubview(label)
        y += 24
    }

    private func addSliderRow(
        title: String,
        minV: Float,
        maxV: Float,
        value: Float,
        y: inout CGFloat,
        in container: UIView,
        format: @escaping (Float) -> String
    ) -> (UISlider, UILabel) {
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
        valueLabel.text = format(value)
        valueLabel.frame = CGRect(x: 216, y: y, width: 108, height: 20)
        container.addSubview(valueLabel)

        let slider = UISlider()
        slider.minimumValue = minV
        slider.maximumValue = maxV
        slider.value = value
        slider.frame = CGRect(x: 16, y: y + 22, width: 308, height: 28)
        slider.addAction(UIAction { [weak self] _ in
            valueLabel.text = format(slider.value)
            self?.updateCost()
        }, for: .valueChanged)
        container.addSubview(slider)

        y += 56
        return (slider, valueLabel)
    }

    private func makeButton(title: String, color: UIColor) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 15)
        button.backgroundColor = color
        button.layer.cornerRadius = 10
        return button
    }

    private func updateHint() {
        switch kindSeg.selectedSegmentIndex {
        case 1:
            hintLabel.text = "⚓ Якорь: летит вперёд и тянет тебя к точке попадания. Заберись на крышу или притянись к врагу!"
        case 2:
            hintLabel.text = "🚀 Копьё: садишься верхом и рулишь стиком. В конце — взрыв! Стиком влево-вправо — повороты."
        case 3:
            hintLabel.text = "🌧️ Дождь: снаряды падают с неба на точку прицела. Количество удваивается!"
        case 4:
            hintLabel.text = "🌊 Волна: идёт по земле и сшибает всех на пути. Через воду не проходит — держит землю."
        case 5:
            hintLabel.text = "💥 Рывок: резкий бросок вперёд + лечение на половину урона. Урон слайдером = сила лечения."
        default:
            hintLabel.text = "Снаряд: летит прямо или веером. Пробитие — сквозь нескольких врагов, раскалывание — делится при ударе."
        }
    }
    func buildDef() -> AbilityDef {
        var def = AbilityDef()
        let rawName = nameField.text ?? ""
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        def.name = trimmed.isEmpty ? "Моя сила" : trimmed
        def.element = max(0, elementSeg.selectedSegmentIndex)
        def.kind = max(0, kindSeg.selectedSegmentIndex)
        def.damage = damageSlider.value
        def.speed = speedSlider.value
        def.size = sizeSlider.value
        def.count = Int(countSlider.value.rounded())
        def.homing = homingSlider.value > 5
        def.homingStrength = homingSlider.value / 100
        def.pierce = Int(pierceSlider.value.rounded())
        def.split = splitSwitch.isOn
        return def
    }

    private func updateCost() {
        guard let damageSlider = damageSlider, let countSlider = countSlider,
              let sizeSlider = sizeSlider, let homingSlider = homingSlider,
              let pierceSlider = pierceSlider, let splitSwitch = splitSwitch else { return }
        let damage = Int(damageSlider.value)
        let count = Int(countSlider.value.rounded())
        let size = Int(sizeSlider.value * 10)
        let pierce = Int(pierceSlider.value.rounded())
        let kind = max(0, kindSeg.selectedSegmentIndex)
        var cost = damage + count * 8 + size + pierce * 12 + Int(homingSlider.value / 100 * 20)
        if splitSwitch.isOn { cost += 15 }
        if kind == 2 { cost += 20 }
        if kind == 1 { cost += 10 }
        if kind == 3 { cost += 15 }
        if kind == 4 { cost += 10 }
        if kind == 5 { cost += 5 }
        costLabel.text = "Цена силы: \(cost) / 120" + (cost > 120 ? "  ⚠️ Слишком мощно!" : "")
        costLabel.textColor = cost <= 120 ? UIColor.systemGreen : UIColor.systemRed
        saveButton?.isEnabled = cost <= 120
        saveButton?.alpha = cost <= 120 ? 1 : 0.4
    }
}
