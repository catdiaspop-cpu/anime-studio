import UIKit

/// Универсальный конструктор способностей: способность = программа из блоков
/// с логикой (циклы, условия, паузы). Блоков можно добавлять сколько угодно,
/// переставлять, дублировать и удалять. Можно создавать несколько способностей,
/// редактировать, дублировать и удалять уже сохранённые (библиотека сверху).
/// Движок исполняет программу по шагам сверху вниз.
final class AbilityConstructorView: UIView {
    /// Вызывается после сохранения/удаления: индекс сохранённой способности (или nil).
    var onSaved: ((Int?) -> Void)?

    private let game: Game
    private let card = UIView()
    private let scroll = UIScrollView()
    private let content = UIView()
    private let bottomBar = UIView()
    private var titleLabel: UILabel!
    private let nameField = UITextField()
    private let customBlockNameField = UITextField()
    private let elementSeg = UISegmentedControl(items: ["🔥 Огонь", "❄️ Лёд", "⚡ Молния", "🌑 Тьма"])
    private var sizeSlider: UISlider!
    private var sizeValue: UILabel!
    private let blocksStack = UIView()
    private let costLabel = UILabel()
    private var testButton: UIButton!
    private var saveButton: UIButton!

    private let libraryScroll = UIScrollView()
    private let customBlockScroll = UIScrollView()
    private let modeLabel = UILabel()
    private var duplicateButton: UIButton!
    private var deleteAbilityButton: UIButton!

    private var draftBlocks: [AbilityBlock] = []
    private var editingIndex: Int?
    private var insertAfterIndex: Int?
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
        BlockMeta(name: "🦘 Прыжок", p1Title: "Сила", p1Min: 4, p1Max: 30, p1Def: 14, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: true, needsP2: false),
        BlockMeta(name: "✳️ Веер", p1Title: "Снарядов", p1Min: 1, p1Max: 9, p1Def: 5, p2Title: "Урон", p2Min: 1, p2Max: 120, p2Def: 20, needsP1: true, needsP2: true),
        BlockMeta(name: "🛡 Щит", p1Title: "Секунды", p1Min: 1, p1Max: 8, p1Def: 3, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: true, needsP2: false),
        BlockMeta(name: "❄️ Нова", p1Title: "Радиус", p1Min: 2, p1Max: 20, p1Def: 8, p2Title: "Замедление, с", p2Min: 0.5, p2Max: 5, p2Def: 2, needsP1: true, needsP2: true),
        BlockMeta(name: "🗡️ Удар мечом", p1Title: "Урон", p1Min: 1, p1Max: 150, p1Def: 35, p2Title: "Дальность", p2Min: 1.5, p2Max: 6, p2Def: 3, needsP1: true, needsP2: true),
        BlockMeta(name: "🗡️ Летящий меч", p1Title: "Скорость", p1Min: 8, p1Max: 60, p1Def: 30, p2Title: "Урон", p2Min: 1, p2Max: 150, p2Def: 40, needsP1: true, needsP2: true),
        BlockMeta(name: "✨ Вспышка в точке", p1Title: "Размер", p1Min: 0.5, p1Max: 4, p1Def: 1.2, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: true, needsP2: false),
        BlockMeta(name: "✨ Вспышка на себе", p1Title: "Размер", p1Min: 0.5, p1Max: 4, p1Def: 1.2, p2Title: "", p2Min: 0, p2Max: 1, p2Def: 0, needsP1: true, needsP2: false)
    ]

    init(game: Game) {
        self.game = game
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Открыть конструктор сразу на редактировании существующей способности.
    func showAbility(at index: Int) {
        loadAbility(index)
    }

    private func setup() {
        backgroundColor = UIColor.black.withAlphaComponent(0.6)
        card.backgroundColor = UIColor(red: 0.09, green: 0.10, blue: 0.14, alpha: 1)
        card.layer.cornerRadius = 16
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        addSubview(card)

        titleLabel = UILabel()
        titleLabel.text = "✨ КОНСТРУКТОР СПОСОБНОСТЕЙ"
        titleLabel.textColor = .white
        titleLabel.font = UIFont.boldSystemFont(ofSize: 17)
        titleLabel.frame = CGRect(x: 16, y: 12, width: 280, height: 26)
        card.addSubview(titleLabel)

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

        costLabel.font = UIFont.boldSystemFont(ofSize: 13)
        bottomBar.addSubview(costLabel)

        testButton = makeBottomButton(title: "🧪 ТЕСТ", color: UIColor(red: 0.85, green: 0.55, blue: 0.15, alpha: 1))
        testButton.addAction(UIAction { [weak self] _ in
            guard let self = self, !self.draftBlocks.isEmpty else { return }
            self.game.castCustom(self.buildDef())
            self.removeFromSuperview()
        }, for: .touchUpInside)
        bottomBar.addSubview(testButton)

        saveButton = makeBottomButton(title: "✨ СОХРАНИТЬ", color: UIColor(red: 0.20, green: 0.65, blue: 0.35, alpha: 1))
        saveButton.addAction(UIAction { [weak self] _ in
            // Сохраняем и остаёмся в конструкторе: можно сразу править/дублировать дальше.
            _ = self?.saveDraft(asNew: false)
        }, for: .touchUpInside)
        bottomBar.addSubview(saveButton)

        scroll.frame = CGRect(x: 0, y: 48, width: 340, height: 460)
        card.addSubview(scroll)
        content.frame = CGRect(x: 0, y: 0, width: 340, height: 900)
        scroll.addSubview(content)

        var y: CGFloat = 8

        // Библиотека своих способностей: новая + все сохранённые (листается вбок).
        addSectionLabel("📚 ТВОИ СПОСОБНОСТИ — нажми, чтобы редактировать", y: &y, in: content)
        libraryScroll.frame = CGRect(x: 16, y: y, width: 308, height: 42)
        libraryScroll.showsHorizontalScrollIndicator = false
        libraryScroll.alwaysBounceHorizontal = true
        content.addSubview(libraryScroll)
        y += 50

        duplicateButton = makePaletteButton(title: "⧉ Дублировать")
        duplicateButton.frame = CGRect(x: 16, y: y, width: 148, height: 34)
        duplicateButton.addAction(UIAction { [weak self] _ in
            self?.duplicateCurrentAbility()
        }, for: .touchUpInside)
        content.addSubview(duplicateButton)

        deleteAbilityButton = makePaletteButton(title: "🗑 Удалить")
        deleteAbilityButton.setTitleColor(UIColor.systemRed, for: .normal)
        deleteAbilityButton.frame = CGRect(x: 176, y: y, width: 148, height: 34)
        deleteAbilityButton.addAction(UIAction { [weak self] _ in
            self?.deleteCurrentAbility()
        }, for: .touchUpInside)
        content.addSubview(deleteAbilityButton)
        y += 42

        modeLabel.textColor = UIColor(white: 1, alpha: 0.65)
        modeLabel.font = UIFont.systemFont(ofSize: 12)
        modeLabel.frame = CGRect(x: 16, y: y, width: 308, height: 20)
        content.addSubview(modeLabel)
        y += 24

        nameField.placeholder = "Название силы"
        nameField.text = "Моя сила"
        nameField.textColor = .white
        nameField.backgroundColor = UIColor(white: 1, alpha: 0.12)
        nameField.layer.cornerRadius = 8
        nameField.font = UIFont.systemFont(ofSize: 16)
        nameField.returnKeyType = .done
        nameField.frame = CGRect(x: 16, y: y, width: 308, height: 40)
        nameField.addAction(UIAction { [weak self] _ in self?.updateModeUI() }, for: .editingChanged)
        nameField.addAction(UIAction { [weak self] _ in self?.nameField.resignFirstResponder() }, for: .editingDidEndOnExit)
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

        // Готовые шаблоны программ — один тап загружает программу в редактор.
        addSectionLabel("🧪 ШАБЛОНЫ — готовые программы", y: &y, in: content)
        let templateScroll = UIScrollView()
        templateScroll.frame = CGRect(x: 16, y: y, width: 308, height: 40)
        templateScroll.showsHorizontalScrollIndicator = false
        templateScroll.alwaysBounceHorizontal = true
        content.addSubview(templateScroll)
        let templates: [(String, CGFloat)] = [
            ("🧪 Очередь", 112),
            ("⚓ Якорь-лёт", 138),
            ("🌧️ Умный дождь", 158),
            ("🧲 Маг", 104)
        ]
        var tx: CGFloat = 0
        for (idx, item) in templates.enumerated() {
            let btn = makePaletteButton(title: item.0)
            btn.frame = CGRect(x: tx, y: 2, width: item.1, height: 36)
            btn.addAction(UIAction { [weak self] _ in
                self?.loadTemplate(idx)
            }, for: .touchUpInside)
            templateScroll.addSubview(btn)
            tx += item.1 + 10
        }
        templateScroll.contentSize = CGSize(width: tx + 6, height: 40)
        y += 48

        // Палитра блоков: горизонтальная лента (листается вбок), программа сразу под ней.
        addSectionLabel("➕ БЛОКИ — листай → и нажимай, чтобы добавить", y: &y, in: content)
        let paletteScroll = UIScrollView()
        paletteScroll.frame = CGRect(x: 16, y: y, width: 308, height: 42)
        paletteScroll.showsHorizontalScrollIndicator = false
        paletteScroll.alwaysBounceHorizontal = true
        content.addSubview(paletteScroll)
        var px: CGFloat = 0
        for (idx, meta) in metas.enumerated() {
            let bw = CGFloat(min(176, max(108, meta.name.count * 9 + 28)))
            let btn = makePaletteButton(title: meta.name)
            btn.frame = CGRect(x: px, y: 2, width: bw, height: 38)
            btn.addAction(UIAction { [weak self] _ in
                self?.addBlock(type: idx)
            }, for: .touchUpInside)
            paletteScroll.addSubview(btn)
            px += bw + 10
        }
        paletteScroll.contentSize = CGSize(width: px + 6, height: 42)
        y += 50

        addSectionLabel("🧩 МОИ БЛОКИ — удерживай чип, чтобы удалить", y: &y, in: content)
        customBlockNameField.placeholder = "Название моего блока"
        customBlockNameField.textColor = .white
        customBlockNameField.backgroundColor = UIColor(white: 1, alpha: 0.12)
        customBlockNameField.layer.cornerRadius = 8
        customBlockNameField.font = UIFont.systemFont(ofSize: 14)
        customBlockNameField.returnKeyType = .done
        customBlockNameField.frame = CGRect(x: 16, y: y, width: 188, height: 36)
        customBlockNameField.addAction(UIAction { [weak self] _ in self?.customBlockNameField.resignFirstResponder() }, for: .editingDidEndOnExit)
        content.addSubview(customBlockNameField)
        let saveBlockButton = makePaletteButton(title: "💾 Сохранить")
        saveBlockButton.frame = CGRect(x: 212, y: y, width: 112, height: 36)
        saveBlockButton.addAction(UIAction { [weak self] _ in
            self?.saveCurrentAsCustomBlock()
        }, for: .touchUpInside)
        content.addSubview(saveBlockButton)
        y += 44
        customBlockScroll.frame = CGRect(x: 16, y: y, width: 308, height: 40)
        customBlockScroll.showsHorizontalScrollIndicator = false
        customBlockScroll.alwaysBounceHorizontal = true
        content.addSubview(customBlockScroll)
        y += 48
        rebuildCustomBlockChips()

        addSectionLabel("🧩 ТВОЯ ПРОГРАММА — тап по номеру = точка вставки 📍", y: &y, in: content)
        stackTopY = y
        blocksStack.frame = CGRect(x: 0, y: y, width: 340, height: 10)
        content.addSubview(blocksStack)

        startNewDraft()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = min(CGFloat(340), bounds.width - 16)
        let h = min(CGFloat(720), bounds.height - 20)
        card.frame = CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
        bottomBar.frame = CGRect(x: 0, y: h - 72, width: w, height: 72)
        scroll.frame = CGRect(x: 0, y: 48, width: w, height: h - 48 - 72)
        costLabel.frame = CGRect(x: 16, y: 4, width: w - 32, height: 22)
        testButton.frame = CGRect(x: 16, y: 30, width: w / 2 - 24, height: 36)
        saveButton.frame = CGRect(x: w / 2 + 8, y: 30, width: w / 2 - 24, height: 36)
    }

    // MARK: Ability library (create / edit / duplicate / delete)

    private func elementEmoji(_ element: Int) -> String {
        switch element {
        case 1: return "❄️"
        case 2: return "⚡"
        case 3: return "🌑"
        default: return "🔥"
        }
    }

    private func makeLibraryChip(title: String, selected: Bool) -> UIButton {
        let button = makePaletteButton(title: title)
        button.backgroundColor = selected
            ? UIColor(red: 0.20, green: 0.62, blue: 0.35, alpha: 1)
            : UIColor(white: 1, alpha: 0.10)
        button.layer.cornerRadius = 14
        return button
    }

    private func rebuildLibrary() {
        for sub in libraryScroll.subviews {
            sub.removeFromSuperview()
        }
        var x: CGFloat = 0

        let newTitle = game.customs.isEmpty ? "➕ Новая способность" : "➕ Новая"
        let newWidth: CGFloat = game.customs.isEmpty ? 308 : 116
        let newButton = makeLibraryChip(title: newTitle, selected: editingIndex == nil)
        newButton.frame = CGRect(x: x, y: 3, width: newWidth, height: 36)
        newButton.addAction(UIAction { [weak self] _ in
            self?.startNewDraft()
        }, for: .touchUpInside)
        libraryScroll.addSubview(newButton)
        x += newWidth + 10

        for i in game.customs.indices {
            let def = game.customs[i]
            let title = "\(elementEmoji(def.element)) \(def.name)"
            let width = CGFloat(min(200, max(116, title.count * 9 + 36)))
            let chip = makeLibraryChip(title: title, selected: editingIndex == i)
            chip.frame = CGRect(x: x, y: 3, width: width, height: 36)
            chip.addAction(UIAction { [weak self] _ in
                self?.loadAbility(i)
            }, for: .touchUpInside)
            libraryScroll.addSubview(chip)
            x += width + 10
        }
        libraryScroll.contentSize = CGSize(width: x + 6, height: 42)
    }

    private func updateModeUI() {
        if let idx = editingIndex, game.customs.indices.contains(idx) {
            modeLabel.text = "✏️ Редактируем: \(game.customs[idx].name)"
        } else {
            modeLabel.text = "🆕 Новая способность — нажми «Сохранить»"
        }
        duplicateButton?.setTitle(editingIndex == nil ? "💾 Как новую" : "⧉ Дублировать", for: .normal)
        let canDelete = editingIndex != nil
        deleteAbilityButton?.isEnabled = canDelete
        deleteAbilityButton?.alpha = canDelete ? 1 : 0.4
    }

    private func uniqueName(_ base: String, excluding index: Int?) -> String {
        var name = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = "Моя сила" }
        func exists(_ candidate: String) -> Bool {
            for (idx, item) in game.customs.enumerated() where idx != index {
                if item.name == candidate { return true }
            }
            return false
        }
        if !exists(name) { return name }
        var i = 2
        while exists("\(name) \(i)") { i += 1 }
        return "\(name) \(i)"
    }

    private func defaultDraftBlocks() -> [AbilityBlock] {
        [
            AbilityBlock(type: 0, p1: 26, p2: 26),
            AbilityBlock(type: 6, p1: 0.4, p2: 0),
            AbilityBlock(type: 0, p1: 26, p2: 26)
        ]
    }

    private func startNewDraft() {
        editingIndex = nil
        insertAfterIndex = nil
        draftBlocks = defaultDraftBlocks()
        nameField.text = uniqueName("Моя сила", excluding: nil)
        elementSeg.selectedSegmentIndex = 0
        if let slider = sizeSlider {
            slider.value = 1
            sizeValue?.text = "1.0"
        }
        rebuildLibrary()
        rebuildList()
        updateCost()
        updateModeUI()
    }

    private func loadAbility(_ index: Int) {
        guard game.customs.indices.contains(index) else {
            startNewDraft()
            return
        }
        let def = game.customs[index]
        editingIndex = index
        insertAfterIndex = nil
        draftBlocks = normalizedBlocks(def.blocks)
        nameField.text = def.name
        elementSeg.selectedSegmentIndex = min(max(def.element, 0), 3)
        if let slider = sizeSlider {
            slider.value = def.size
            sizeValue?.text = String(format: "%.1f", slider.value)
        }
        rebuildLibrary()
        rebuildList()
        updateCost()
        updateModeUI()
    }

    private func duplicateCurrentAbility() {
        _ = saveDraft(asNew: true)
    }

    private func deleteCurrentAbility() {
        guard let idx = editingIndex, game.customs.indices.contains(idx) else { return }
        game.customs.remove(at: idx)
        game.checkQuests()
        game.saveAll()
        onSaved?(nil)
        startNewDraft()
    }

    private func loadTemplate(_ kind: Int) {
        editingIndex = nil
        insertAfterIndex = nil
        switch kind {
        case 0:
            nameField.text = uniqueName("Очередь", excluding: nil)
            draftBlocks = [
                AbilityBlock(type: 7, p1: 5, p2: 0),
                AbilityBlock(type: 0, p1: 30, p2: 18),
                AbilityBlock(type: 6, p1: 0.12, p2: 0),
                AbilityBlock(type: 8, p1: 0, p2: 0)
            ]
        case 1:
            nameField.text = uniqueName("Якорь-лёт", excluding: nil)
            draftBlocks = [
                AbilityBlock(type: 1, p1: 34, p2: 10),
                AbilityBlock(type: 6, p1: 0.25, p2: 0),
                AbilityBlock(type: 17, p1: 0, p2: 0)
            ]
        case 2:
            nameField.text = uniqueName("Умный дождь", excluding: nil)
            draftBlocks = [
                AbilityBlock(type: 9, p1: 16, p2: 0),
                AbilityBlock(type: 3, p1: 10, p2: 16),
                AbilityBlock(type: 10, p1: 0, p2: 0),
                AbilityBlock(type: 11, p1: 5, p2: 45)
            ]
        case 3:
            nameField.text = uniqueName("Маг", excluding: nil)
            draftBlocks = [
                AbilityBlock(type: 12, p1: 14, p2: 7),
                AbilityBlock(type: 16, p1: 5, p2: 18),
                AbilityBlock(type: 5, p1: 24, p2: 0)
            ]
        default:
            nameField.text = uniqueName("Моя сила", excluding: nil)
            draftBlocks = defaultDraftBlocks()
        }
        rebuildLibrary()
        rebuildList()
        updateCost()
        updateModeUI()
        scrollProgramToBottom()
    }

    // MARK: Custom blocks (user-defined reusable fragments)

    private func uniqueBlockName(_ base: String) -> String {
        var name = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = "Мой блок" }
        if !game.customBlocks.contains(where: { $0.name == name }) { return name }
        var i = 2
        while game.customBlocks.contains(where: { $0.name == "\(name) \(i)" }) { i += 1 }
        return "\(name) \(i)"
    }

    private func saveCurrentAsCustomBlock() {
        let fragment = normalizedBlocks(draftBlocks)
        guard !fragment.isEmpty else { return }
        let raw = (customBlockNameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let base = raw.isEmpty ? (nameField.text ?? "Мой блок") : raw
        let name = uniqueBlockName(base)
        game.customBlocks.append(CustomBlockDef(name: name, blocks: fragment))
        game.saveCustomBlocks()
        customBlockNameField.text = ""
        rebuildCustomBlockChips()
    }

    private func rebuildCustomBlockChips() {
        for sub in customBlockScroll.subviews {
            sub.removeFromSuperview()
        }
        if game.customBlocks.isEmpty {
            let hint = UILabel()
            hint.text = "Пока нет своих блоков — собери программу и нажми «Сохранить»"
            hint.textColor = UIColor(white: 1, alpha: 0.55)
            hint.font = UIFont.systemFont(ofSize: 12)
            hint.frame = CGRect(x: 0, y: 10, width: 308, height: 20)
            customBlockScroll.addSubview(hint)
            customBlockScroll.contentSize = CGSize(width: 308, height: 40)
            return
        }
        var x: CGFloat = 0
        for i in game.customBlocks.indices {
            let def = game.customBlocks[i]
            let title = "🧩 " + def.name
            let width = CGFloat(min(200, max(116, title.count * 9 + 36)))
            let chip = makeLibraryChip(title: title, selected: false)
            chip.frame = CGRect(x: x, y: 2, width: width, height: 36)
            chip.tag = i
            chip.addAction(UIAction { [weak self] _ in
                self?.insertCustomBlock(at: i)
            }, for: .touchUpInside)
            chip.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(customBlockLongPress(_:))))
            customBlockScroll.addSubview(chip)
            x += width + 10
        }
        customBlockScroll.contentSize = CGSize(width: x + 6, height: 40)
    }

    @objc private func customBlockLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let view = gesture.view else { return }
        deleteCustomBlock(at: view.tag)
    }

    private func deleteCustomBlock(at index: Int) {
        guard game.customBlocks.indices.contains(index) else { return }
        game.customBlocks.remove(at: index)
        game.saveCustomBlocks()
        rebuildCustomBlockChips()
    }

    private func insertionIndex() -> Int {
        guard let after = insertAfterIndex else { return draftBlocks.count }
        return min(max(after + 1, 0), draftBlocks.count)
    }

    private func insertCustomBlock(at index: Int) {
        guard game.customBlocks.indices.contains(index) else { return }
        let fragment = normalizedBlocks(game.customBlocks[index].blocks)
        guard !fragment.isEmpty else { return }
        let pos = insertionIndex()
        draftBlocks.insert(contentsOf: fragment, at: pos)
        insertAfterIndex = pos + fragment.count - 1
        rebuildList()
        updateCost()
        scrollToBlock(pos)
    }

    private func scrollToBlock(_ index: Int) {
        guard blocksStack.subviews.indices.contains(index) else {
            scrollProgramToBottom()
            return
        }
        let rowY = stackTopY + blocksStack.subviews[index].frame.origin.y
        let targetY = max(0, rowY - 70)
        scroll.setContentOffset(CGPoint(x: 0, y: targetY), animated: true)
    }

    // MARK: Block list editing

    private func scrollProgramToBottom() {
        let targetY = max(0, scroll.contentSize.height - scroll.bounds.height)
        scroll.setContentOffset(CGPoint(x: 0, y: targetY), animated: true)
    }

    private func addBlock(type: Int) {
        let meta = metas[type]
        let pos = insertionIndex()
        draftBlocks.insert(AbilityBlock(type: type, p1: meta.p1Def, p2: meta.p2Def), at: pos)
        insertAfterIndex = pos
        rebuildList()
        updateCost()
        scrollToBlock(pos)
    }

    private func duplicateBlock(index: Int) {
        guard draftBlocks.indices.contains(index) else { return }
        draftBlocks.insert(draftBlocks[index], at: index + 1)
        insertAfterIndex = index + 1
        rebuildList()
        updateCost()
        scrollProgramToBottom()
    }

    private func moveBlock(index: Int, dir: Int) {
        let target = index + dir
        guard draftBlocks.indices.contains(index), draftBlocks.indices.contains(target) else { return }
        draftBlocks.swapAt(index, target)
        insertAfterIndex = nil
        rebuildList()
    }

    private func deleteBlock(index: Int) {
        guard draftBlocks.indices.contains(index) else { return }
        draftBlocks.remove(at: index)
        insertAfterIndex = nil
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
            hint.text = "Пока пусто — добавляй блоки лентой выше 👆"
            hint.textColor = UIColor(white: 1, alpha: 0.55)
            hint.font = UIFont.systemFont(ofSize: 13)
            hint.frame = CGRect(x: 16, y: 4, width: 308, height: 20)
            blocksStack.addSubview(hint)
            y = 28
        }
        var depth = 0
        for i in draftBlocks.indices {
            let b = draftBlocks[i]
            let meta = metas[b.type]

            // Вложенность логики: тело цикла/если сдвигается вправо с направляющей.
            var displayDepth = depth
            if b.type == 8 || b.type == 10 {
                depth = max(0, depth - 1)
                displayDepth = depth
            }

            var rowH: CGFloat = 36
            if meta.needsP1 { rowH += 28 }
            if meta.needsP2 { rowH += 28 }
            if b.type == 0 { rowH += 30 }

            let isLogic = b.type == 7 || b.type == 8 || b.type == 9 || b.type == 10
            let row = UIView()
            if b.type == 7 || b.type == 9 {
                row.backgroundColor = UIColor.systemYellow.withAlphaComponent(0.13)
            } else if b.type == 8 || b.type == 10 {
                row.backgroundColor = UIColor.systemCyan.withAlphaComponent(0.12)
            } else {
                row.backgroundColor = UIColor(white: 1, alpha: 0.07)
            }
            row.layer.cornerRadius = 10
            if isLogic {
                row.layer.borderWidth = 1
                row.layer.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor
            }
            if insertAfterIndex == i {
                row.layer.borderWidth = 2
                row.layer.borderColor = UIColor.systemGreen.cgColor
            }
            row.frame = CGRect(x: 8, y: y, width: 324, height: rowH)
            blocksStack.addSubview(row)

            if isLogic || displayDepth > 0 {
                let guide = UIView()
                guide.backgroundColor = UIColor.systemYellow.withAlphaComponent(displayDepth > 0 ? 0.55 : 0.25)
                guide.layer.cornerRadius = 2
                guide.frame = CGRect(x: 6 + CGFloat(displayDepth) * 10, y: 6, width: 4, height: rowH - 12)
                row.addSubview(guide)
            }

            let isInsertPoint = insertAfterIndex == i
            let title = UIButton(type: .system)
            title.setTitle("\(i + 1). \(meta.name)" + (isInsertPoint ? " 📍" : ""), for: .normal)
            title.setTitleColor(isInsertPoint ? UIColor.systemGreen : .white, for: .normal)
            title.titleLabel?.font = UIFont.boldSystemFont(ofSize: 13)
            title.contentHorizontalAlignment = .left
            title.frame = CGRect(x: 14 + CGFloat(displayDepth) * 12, y: 4, width: 158, height: 24)
            title.addAction(UIAction { [weak self] _ in
                guard let self = self else { return }
                self.insertAfterIndex = (self.insertAfterIndex == i) ? nil : i
                self.rebuildList()
            }, for: .touchUpInside)
            row.addSubview(title)

            let copyBtn = makeMiniButton(title: "📋", color: .white)
            copyBtn.frame = CGRect(x: 176, y: 3, width: 30, height: 30)
            copyBtn.addAction(UIAction { [weak self] _ in self?.duplicateBlock(index: i) }, for: .touchUpInside)
            row.addSubview(copyBtn)

            let upBtn = makeMiniButton(title: "▲", color: .white)
            upBtn.frame = CGRect(x: 210, y: 3, width: 30, height: 30)
            upBtn.addAction(UIAction { [weak self] _ in self?.moveBlock(index: i, dir: -1) }, for: .touchUpInside)
            row.addSubview(upBtn)

            let downBtn = makeMiniButton(title: "▼", color: .white)
            downBtn.frame = CGRect(x: 244, y: 3, width: 30, height: 30)
            downBtn.addAction(UIAction { [weak self] _ in self?.moveBlock(index: i, dir: 1) }, for: .touchUpInside)
            row.addSubview(downBtn)

            let delBtn = makeMiniButton(title: "✕", color: UIColor.systemRed)
            delBtn.frame = CGRect(x: 278, y: 3, width: 30, height: 30)
            delBtn.addAction(UIAction { [weak self] _ in self?.deleteBlock(index: i) }, for: .touchUpInside)
            row.addSubview(delBtn)

            var paramY: CGFloat = 32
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
                let fmt2: (Float) -> String = meta.p2Max <= 5
                    ? { String(format: "%.1f", $0) }
                    : { "\(Int($0.rounded()))" }
                addParamRow(to: row, y: paramY, title: meta.p2Title,
                            minV: meta.p2Min, maxV: meta.p2Max, value: b.p2, format: fmt2) { [weak self] val in
                    self?.draftBlocks[i].p2 = val
                    self?.updateCost()
                }
                paramY += 28
            }
            if b.type == 0 || b.type == 23 {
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

            if b.type == 7 || b.type == 9 {
                depth += 1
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
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.75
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

    // MARK: Cost, validation & build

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
        case 19:
            return 10 + Int(b.p1) * 2 + Int(b.p2 * 0.5)
        case 20:
            return 12 + Int(b.p1 * 4)
        case 21:
            return 10 + Int(b.p1 * 0.5) + Int(b.p2 * 4)
        case 22:
            return 12 + Int(b.p1 * 0.5) + Int(b.p2 * 2)
        case 23:
            return 16 + Int(b.p2 * 0.5) + ((b.flags >> 2) & 3) * 6 + ((b.flags & 2) != 0 ? 12 : 0) + ((b.flags & 1) != 0 ? 10 : 0)
        case 24, 25:
            return 4 + Int(b.p1 * 4)
        default:
            return 0
        }
    }

    private func currentCost() -> Int {
        guard let slider = sizeSlider else { return 10 }
        var cost = Int(slider.value * 10)
        for b in draftBlocks {
            cost += blockCost(b)
        }
        return cost
    }

    private func hasLogicMismatch() -> Bool {
        var depth = 0
        for b in draftBlocks {
            if b.type == 7 || b.type == 9 {
                depth += 1
            } else if b.type == 8 || b.type == 10 {
                if depth == 0 { return true }
                depth -= 1
            }
        }
        return depth > 0
    }

    private func updateCost() {
        guard sizeSlider != nil else { return }
        let cost = currentCost()
        let empty = draftBlocks.isEmpty
        let mismatch = !empty && hasLogicMismatch()
        var text = "💰 Цена: \(cost)/300 · блоков: \(draftBlocks.count)"
        if empty {
            text += " · добавь блоки"
        } else if cost > 300 {
            text += " · слишком мощно"
        } else if mismatch {
            text += " · при сохранении добавлю ⏹"
        }
        costLabel.text = text
        costLabel.textColor = (empty || cost > 300)
            ? UIColor.systemRed
            : (mismatch ? UIColor.systemOrange : UIColor.systemGreen)
        let canSave = !empty && cost <= 300
        saveButton?.isEnabled = canSave
        saveButton?.alpha = canSave ? 1 : 0.4
        testButton?.isEnabled = !empty
        testButton?.alpha = !empty ? 1 : 0.4
    }

    /// Приводит программу к валидному виду: клампит параметры, убирает лишние
    /// «концы» логики и дописывает недостающие в конце.
    private func normalizedBlocks(_ input: [AbilityBlock]) -> [AbilityBlock] {
        var out: [AbilityBlock] = []
        var stack: [Int] = []
        for inputBlock in input where metas.indices.contains(inputBlock.type) {
            var b = inputBlock
            let meta = metas[b.type]
            if meta.needsP1 {
                b.p1 = min(max(b.p1, meta.p1Min), meta.p1Max)
            } else {
                b.p1 = 0
            }
            if meta.needsP2 {
                b.p2 = min(max(b.p2, meta.p2Min), meta.p2Max)
            } else {
                b.p2 = 0
            }
            if b.type == 8 || b.type == 10 {
                if stack.isEmpty { continue }
                stack.removeLast()
                out.append(b)
                continue
            }
            out.append(b)
            if b.type == 7 || b.type == 9 {
                stack.append(b.type)
            }
        }
        while let open = stack.popLast() {
            out.append(AbilityBlock(type: open == 7 ? 8 : 10, p1: 0, p2: 0))
        }
        return out
    }

    @discardableResult
    private func saveDraft(asNew: Bool) -> Int? {
        let normalized = normalizedBlocks(draftBlocks)
        guard !normalized.isEmpty, currentCost() <= 300 else { return nil }

        var def = buildDef()
        def.blocks = normalized
        def.name = uniqueName(def.name, excluding: asNew ? nil : editingIndex)

        if !asNew, let idx = editingIndex, game.customs.indices.contains(idx) {
            game.customs[idx] = def
            editingIndex = idx
        } else {
            game.customs.append(def)
            editingIndex = game.customs.count - 1
        }

        draftBlocks = def.blocks
        nameField.text = def.name
        game.checkQuests()
        game.saveAll()
        onSaved?(editingIndex)
        rebuildLibrary()
        rebuildList()
        updateCost()
        updateModeUI()
        return editingIndex
    }

    func buildDef() -> AbilityDef {
        var def = AbilityDef()
        let rawName = nameField.text ?? ""
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        def.name = trimmed.isEmpty ? "Моя сила" : trimmed
        def.element = max(0, elementSeg.selectedSegmentIndex)
        def.size = sizeSlider.value
        def.blocks = normalizedBlocks(draftBlocks)
        return def
    }
}
