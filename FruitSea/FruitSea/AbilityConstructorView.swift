import UIKit

/// Универсальный конструктор способностей: способность = программа из блоков
/// с логикой (циклы, условия, паузы). Блоков можно добавлять сколько угодно,
/// переставлять и удалять. Движок исполняет программу по шагам сверху вниз.
final class AbilityConstructorView: UIView {
    var onSaved: (() -> Void)?

    private let game: Game
    private let card = UIView()
    private let scroll = UIScrollView()
    private let content = UIView()
    private let bottomBar = UIView()
    private let nameField = UITextField()
    private let elementSeg = UISegmentedControl(items: ["🔥 Огонь", "❄️ Лёд", "⚡ Молния", "🌑 Тьма"])
    private var sizeSlider: UISlider!
    private var sizeValue: UILabel!
    private let blocksStack = UIView()
    private let costLabel = UILabel()
    private var testButton: UIButton!
    private var saveButton: UIButton!

    private var draftBlocks: [AbilityBlock] = []
    private var stackTopY: CGFloat = 0

    private struct BlockMeta {
        var name: String
        var p1Title: String
        var p1Min: Float
        var p1Max: Float
        var p1Def: Float
        var p2Title: String
        var p2Min: Float
        var p2Max: Float
        var p2Def: Float
        var needsP1: Bool
        var needsP2: Bool
    }

    private let metas: [BlockMeta] = [
        BlockMeta(name: "🔫 Снаряд", p1Title: "Скорость", p1Min: 6, p1Max: 60, p1Def: 26, p2Title: "Урон", p2Min: 1, p2Max: 120, p2Def: 26, needsP1: true, needsP2: true),
        BlockMeta(name: "⚓ Якорь", p1Title: "Скорость", p1Min: 10, p1Max: 60, p1Def: 30, p2Title: "Урон", p2Min: 0, p2Max: 80, p2Def: 12, needsP1: true, needsP2: true),
        BlockMeta(name: "🚀 Копьё", p1Title: "Скорость", p1Min: 10, p1Max: 50, p1Def: 26, p2Title: "Урон", p2Min: 0, p2Max: 120, p2Def: 30, needsP1: true, needsP2: true),
        BlockMeta(name: "🌧️ Дождь", p1Title: "Капель", p1Min: 1, p1Max: 24, p1Def: 8, p2Title: "Урон", p2Min: 1, p2Max: 80, p2Def: 18, needsP1: true, needsP2: true),
        BlockMeta(name: "🌊 Волна", p1Title: "Скорость", p1Min: 6, p1Max: 40, p1Def: 16, p2Title: "Урон", p2Min: 1, p2Max: 100, p2Def: 24, needsP1: true, needsP2: true),
        BlockMeta(name: "💥 Рывок+хил", p1Title: "Сила", p1Min: 5, p1Max: 80, p1Def: 30, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: true, needsP2: false),
        BlockMeta(name: "⏱ Пауза", p1Title: "Секунды", p1Min: 0.1, p1Max: 5, p1Def: 0.5, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: true, needsP2: false),
        BlockMeta(name: "🔁 Цикл", p1Title: "Повторов", p1Min: 1, p1Max: 20, p1Def: 3, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: true, needsP2: false),
        BlockMeta(name: "⏹ Конец цикла", p1Title: "", p1Min: 0, p1Max: 1, p1Def: 0, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: false, needsP2: false),
        BlockMeta(name: "❓ Если враг рядом", p1Title: "Радиус", p1Min: 1, p1Max: 40, p1Def: 15, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: true, needsP2: false),
        BlockMeta(name: "⏹ Конец если", p1Title: "", p1Min: 0, p1Max: 1, p1Def: 0, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: false, needsP2: false),
        BlockMeta(name: "💣 Взрыв в точке", p1Title: "Радиус", p1Min: 1, p1Max: 15, p1Def: 4, p2Title: "Урон", p2Min: 1, p2Max: 150, p2Def: 40, needsP1: true, needsP2: true),
        BlockMeta(name: "🧲 Притянуть", p1Title: "Радиус", p1Min: 2, p1Max: 30, p1Def: 12, p2Title: "Сила, м", p2Min: 1, p2Max: 20, p2Def: 6, needsP1: true, needsP2: true),
        BlockMeta(name: "💨 Оттолкнуть", p1Title: "Радиус", p1Min: 2, p1Max: 30, p1Def: 12, p2Title: "Сила", p2Min: 1, p2Max: 20, p2Def: 6, needsP1: true, needsP2: true),
        BlockMeta(name: "❤️ Лечение", p1Title: "HP", p1Min: 1, p1Max: 100, p1Def: 30, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: true, needsP2: false),
        BlockMeta(name: "⚡ Рывок", p1Title: "Сила", p1Min: 1, p1Max: 30, p1Def: 12, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: true, needsP2: false),
        BlockMeta(name: "🌀 Поле урона", p1Title: "Радиус", p1Min: 1, p1Max: 12, p1Def: 4, p2Title: "Урон/сек", p2Min: 1, p2Max: 60, p2Def: 15, needsP1: true, needsP2: true),
        BlockMeta(name: "🌀 Телепорт", p1Title: "", p1Min: 0, p1Max: 1, p1Def: 0, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: false, needsP2: false),
        BlockMeta(name: "🦘 Прыжок", p1Title: "Сила", p1Min: 4, p1Max: 30, p1Def: 14, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: true, needsP2: false)
    ]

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

        bottomBar.backgroundColor = UIColor(white: 1, alpha: 0.06)
        card.addSubview(bottomBar)

        costLabel.font = UIFont.boldSystemFont(ofSize: 14)
        bottomBar.addSubview(costLabel)

        testButton = makeBottomButton(title: "🧪 ТЕСТ", color: UIColor(red: 0.85, green: 0.55, blue: 0.15, alpha: 1))
        testButton.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.game.castCustom(self.buildDef())
            self.removeFromSuperview()
        }, for: .touchUpInside)
        bottomBar.addSubview(testButton)

        saveButton = makeBottomButton(title: "✨ СОХРАНИТЬ", color: UIColor(red: 0.20, green: 0.65, blue: 0.35, alpha: 1))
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
        bottomBar.addSubview(saveButton)

        scroll.frame = CGRect(x: 0, y: 48, width: 340, height: 460)
        card.addSubview(scroll)
        content.frame = CGRect(x: 0, y: 0, width: 340, height: 900)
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

        addSectionLabel("Элемент", y: &y, in: content)
        elementSeg.selectedSegmentIndex = 0
        elementSeg.apportionsSegmentWidthsByContent = true
        elementSeg.frame = CGRect(x: 16, y: y, width: 308, height: 34)
        content.addSubview(elementSeg)
        y += 46

        (sizeSlider, sizeValue) = addSliderRow(
            title: "Размер снарядов", minV: 0.6, maxV: 2.2, value: 1, y: &y, in: content,
            format: { String(format: "%.1f", $0) },
            onChange: { [weak self] in self?.updateCost() }
        )

        addSectionLabel("➕ БЛОКИ — нажми, чтобы добавить в программу", y: &y, in: content)
        let paletteY = y
        for (idx, meta) in metas.enumerated() {
            let btn = makePaletteButton(title: meta.name)
            let bx: CGFloat = idx % 2 == 0 ? 16 : 176
            let by = paletteY + CGFloat(idx / 2) * 42
            btn.frame = CGRect(x: bx, y: by, width: 148, height: 34)
            btn.addAction(UIAction { [weak self] _ in
                self?.addBlock(type: idx)
            }, for: .touchUpInside)
            content.addSubview(btn)
        }
        y = paletteY + CGFloat((metas.count + 1) / 2) * 42 + 6

        addSectionLabel("🧩 ТВОЯ ПРОГРАММА (сверху вниз)", y: &y, in: content)
        stackTopY = y
        blocksStack.frame = CGRect(x: 0, y: y, width: 340, height: 10)
        content.addSubview(blocksStack)

        draftBlocks = [
            AbilityBlock(type: 0, p1: 26, p2: 26),
            AbilityBlock(type: 6, p1: 0.4, p2: 0),
            AbilityBlock(type: 0, p1: 26, p2: 26)
        ]
        rebuildList()
        updateCost()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = min(CGFloat(340), bounds.width - 24)
        let h = min(CGFloat(600), bounds.height - 32)
        card.frame = CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
        bottomBar.frame = CGRect(x: 0, y: h - 72, width: w, height: 72)
        scroll.frame = CGRect(x: 0, y: 48, width: w, height: h - 48 - 72)
        costLabel.frame = CGRect(x: 16, y: 4, width: w - 32, height: 22)
        testButton.frame = CGRect(x: 16, y: 30, width: w / 2 - 24, height: 36)
        saveButton.frame = CGRect(x: w / 2 + 8, y: 30, width: w / 2 - 24, height: 36)
    }

    // MARK: Block list editing

    private func addBlock(type: Int) {
        let meta = metas[type]
        draftBlocks.append(AbilityBlock(type: type, p1: meta.p1Def, p2: meta.p2Def))
        rebuildList()
        updateCost()
    }

    private func moveBlock(index: Int, dir: Int) {
        let target = index + dir
        guard draftBlocks.indices.contains(index), draftBlocks.indices.contains(target) else { return }
        draftBlocks.swapAt(index, target)
        rebuildList()
    }

    private func deleteBlock(index: Int) {
        guard draftBlocks.indices.contains(index) else { return }
        draftBlocks.remove(at: index)
        rebuildList()
        updateCost()
    }

    private func rebuildList() {
        for sub in blocksStack.subviews {
            sub.removeFromSuperview()
        }
        var y: CGFloat = 0
        if draftBlocks.isEmpty {
            let hint = UILabel()
            hint.text = "Пока пусто — добавляй блоки кнопками выше 👆"
            hint.textColor = UIColor(white: 1, alpha: 0.55)
            hint.font = UIFont.systemFont(ofSize: 13)
            hint.frame = CGRect(x: 16, y: 4, width: 308, height: 20)
            blocksStack.addSubview(hint)
            y = 28
        }
        for i in draftBlocks.indices {
            let b = draftBlocks[i]
            let meta = metas[b.type]
            var rowH: CGFloat = 36
            if meta.needsP1 { rowH += 28 }
            if meta.needsP2 { rowH += 28 }
            if b.type == 0 { rowH += 30 }

            let row = UIView()
            row.backgroundColor = UIColor(white: 1, alpha: 0.07)
            row.layer.cornerRadius = 10
            row.frame = CGRect(x: 8, y: y, width: 324, height: rowH)
            blocksStack.addSubview(row)

            let title = UILabel()
            title.text = "\(i + 1). \(meta.name)"
            title.textColor = .white
            title.font = UIFont.boldSystemFont(ofSize: 13)
            title.frame = CGRect(x: 10, y: 5, width: 200, height: 20)
            row.addSubview(title)

            let upBtn = makeMiniButton(title: "▲", color: .white)
            upBtn.frame = CGRect(x: 212, y: 4, width: 28, height: 28)
            upBtn.addAction(UIAction { [weak self] _ in self?.moveBlock(index: i, dir: -1) }, for: .touchUpInside)
            row.addSubview(upBtn)

            let downBtn = makeMiniButton(title: "▼", color: .white)
            downBtn.frame = CGRect(x: 244, y: 4, width: 28, height: 28)
            downBtn.addAction(UIAction { [weak self] _ in self?.moveBlock(index: i, dir: 1) }, for: .touchUpInside)
            row.addSubview(downBtn)

            let delBtn = makeMiniButton(title: "✕", color: UIColor.systemRed)
            delBtn.frame = CGRect(x: 276, y: 4, width: 28, height: 28)
            delBtn.addAction(UIAction { [weak self] _ in self?.deleteBlock(index: i) }, for: .touchUpInside)
            row.addSubview(delBtn)

            var paramY: CGFloat = 30
            if meta.needsP1 {
                let fmt1: (Float) -> String = meta.p1Max <= 5
                    ? { String(format: "%.1f", $0) }
                    : { "\(Int($0.rounded()))" }
                addParamRow(to: row, y: paramY, title: meta.p1Title,
                            minV: meta.p1Min, maxV: meta.p1Max, value: b.p1, format: fmt1) { [weak self] val in
                    self?.draftBlocks[i].p1 = val
                    self?.updateCost()
                }
                paramY += 28
            }
            if meta.needsP2 {
                addParamRow(to: row, y: paramY, title: meta.p2Title,
                            minV: meta.p2Min, maxV: meta.p2Max, value: b.p2, format: { "\(Int($0.rounded()))" }) { [weak self] val in
                    self?.draftBlocks[i].p2 = val
                    self?.updateCost()
                }
                paramY += 28
            }
            if b.type == 0 {
                let onColor = UIColor(red: 0.2, green: 0.65, blue: 0.35, alpha: 1)
                let offColor = UIColor(white: 1, alpha: 0.15)
                let pierceNow = (b.flags >> 2) & 3

                let pierceBtn = makeFlagButton(
                    title: pierceNow > 0 ? "Пробитие x\(pierceNow)" : "Пробитие",
                    on: pierceNow > 0, onColor: onColor, offColor: offColor
                )
                pierceBtn.frame = CGRect(x: 10, y: paramY, width: 96, height: 26)
                pierceBtn.addAction(UIAction { [weak self] _ in
                    guard let self = self else { return }
                    let cur = (self.draftBlocks[i].flags >> 2) & 3
                    let next = (cur + 1) % 4
                    self.draftBlocks[i].flags = (self.draftBlocks[i].flags & ~(3 << 2)) | (next << 2)
                    pierceBtn.backgroundColor = next > 0 ? onColor : offColor
                    pierceBtn.setTitle(next > 0 ? "Пробитие x\(next)" : "Пробитие", for: .normal)
                    self.updateCost()
                }, for: .touchUpInside)
                row.addSubview(pierceBtn)

                let splitOn = (b.flags & 2) != 0
                let splitBtn = makeFlagButton(title: "Сплит", on: splitOn, onColor: onColor, offColor: offColor)
                splitBtn.frame = CGRect(x: 112, y: paramY, width: 96, height: 26)
                splitBtn.addAction(UIAction { [weak self] _ in
                    guard let self = self else { return }
                    self.draftBlocks[i].flags ^= 2
                    let on = (self.draftBlocks[i].flags & 2) != 0
                    splitBtn.backgroundColor = on ? onColor : offColor
                    self.updateCost()
                }, for: .touchUpInside)
                row.addSubview(splitBtn)

                let homingOn = (b.flags & 1) != 0
                let homingBtn = makeFlagButton(title: "Хоминг", on: homingOn, onColor: onColor, offColor: offColor)
                homingBtn.frame = CGRect(x: 214, y: paramY, width: 100, height: 26)
                homingBtn.addAction(UIAction { [weak self] _ in
                    guard let self = self else { return }
                    self.draftBlocks[i].flags ^= 1
                    let on = (self.draftBlocks[i].flags & 1) != 0
                    homingBtn.backgroundColor = on ? onColor : offColor
                    self.updateCost()
                }, for: .touchUpInside)
                row.addSubview(homingBtn)
            }

            y += rowH + 8
        }
        blocksStack.frame.size.height = y
        let totalHeight = stackTopY + y + 16
        content.frame.size.height = totalHeight
        scroll.contentSize = CGSize(width: 340, height: totalHeight)
    }

    // MARK: UI helpers

    private func addSectionLabel(_ text: String, y: inout CGFloat, in container: UIView) {
        let label = UILabel()
        label.text = text
        label.textColor = UIColor(white: 1, alpha: 0.55)
        label.font = UIFont.boldSystemFont(ofSize: 13)
        label.frame = CGRect(x: 16, y: y, width: 308, height: 20)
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
        format: @escaping (Float) -> String,
        onChange: (() -> Void)? = nil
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
        slider.addAction(UIAction { _ in
            valueLabel.text = format(slider.value)
            onChange?()
        }, for: .valueChanged)
        container.addSubview(slider)

        y += 56
        return (slider, valueLabel)
    }

    private func addParamRow(
        to row: UIView,
        y: CGFloat,
        title: String,
        minV: Float,
        maxV: Float,
        value: Float,
        format: @escaping (Float) -> String,
        onChange: @escaping (Float) -> Void
    ) {
        let label = UILabel()
        label.text = title
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 11)
        label.frame = CGRect(x: 10, y: y, width: 92, height: 20)
        row.addSubview(label)

        let slider = UISlider()
        slider.minimumValue = minV
        slider.maximumValue = maxV
        slider.value = min(max(value, minV), maxV)
        slider.frame = CGRect(x: 104, y: y - 2, width: 150, height: 24)
        row.addSubview(slider)

        let valueLabel = UILabel()
        valueLabel.text = format(slider.value)
        valueLabel.textColor = .white
        valueLabel.font = UIFont.boldSystemFont(ofSize: 12)
        valueLabel.textAlignment = .right
        valueLabel.frame = CGRect(x: 258, y: y, width: 58, height: 20)
        row.addSubview(valueLabel)

        slider.addAction(UIAction { _ in
            valueLabel.text = format(slider.value)
            onChange(slider.value)
        }, for: .valueChanged)
    }

    private func makePaletteButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 12.5)
        button.backgroundColor = UIColor(white: 1, alpha: 0.10)
        button.layer.cornerRadius = 10
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.3).cgColor
        return button
    }

    private func makeMiniButton(title: String, color: UIColor) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(color, for: .normal)
        button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 13)
        button.backgroundColor = UIColor(white: 1, alpha: 0.12)
        button.layer.cornerRadius = 8
        return button
    }

    private func makeFlagButton(title: String, on: Bool, onColor: UIColor, offColor: UIColor) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 11)
        button.backgroundColor = on ? onColor : offColor
        button.layer.cornerRadius = 8
        return button
    }

    private func makeBottomButton(title: String, color: UIColor) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 15)
        button.backgroundColor = color
        button.layer.cornerRadius = 10
        return button
    }

    // MARK: Cost & build

    private func blockCost(_ b: AbilityBlock) -> Int {
        switch b.type {
        case 0:
            return 8 + Int(b.p2 * 0.6) + ((b.flags >> 2) & 3) * 6 + ((b.flags & 2) != 0 ? 12 : 0) + ((b.flags & 1) != 0 ? 10 : 0)
        case 1:
            return 14 + Int(b.p2 * 0.4)
        case 2:
            return 24 + Int(b.p2 * 0.5)
        case 3:
            return 12 + Int(b.p1) + Int(b.p2 * 0.4)
        case 4:
            return 12 + Int(b.p2 * 0.5)
        case 5:
            return 10 + Int(b.p1 * 0.5)
        case 6:
            return 2 + Int(b.p1 * 4)
        case 7:
            return 6
        case 9:
            return 8
        case 11:
            return 14 + Int(b.p1) + Int(b.p2 * 0.5)
        case 12, 13:
            return 10 + Int(b.p1 * 0.3) + Int(b.p2 * 0.4)
        case 14:
            return 6 + Int(b.p1 * 0.6)
        case 15:
            return 8 + Int(b.p1 * 0.4)
        case 16:
            return 18 + Int(b.p1) + Int(b.p2 * 0.3)
        case 17:
            return 20
        case 18:
            return 4
        default:
            return 0
        }
    }

    private func updateCost() {
        guard let sizeSlider = sizeSlider else { return }
        var cost = Int(sizeSlider.value * 10)
        for b in draftBlocks {
            cost += blockCost(b)
        }
        costLabel.text = "Цена программы: \(cost) / 300" + (cost > 300 ? "  ⚠️ Слишком мощно!" : "")
        costLabel.textColor = cost <= 300 ? UIColor.systemGreen : UIColor.systemRed
        saveButton?.isEnabled = cost <= 300
        saveButton?.alpha = cost <= 300 ? 1 : 0.4
    }

    func buildDef() -> AbilityDef {
        var def = AbilityDef()
        let rawName = nameField.text ?? ""
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        def.name = trimmed.isEmpty ? "Моя сила" : trimmed
        def.element = max(0, elementSeg.selectedSegmentIndex)
        def.size = sizeSlider.value
        def.blocks = draftBlocks
        return def
    }
}
