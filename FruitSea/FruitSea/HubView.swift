import UIKit

/// Главное меню-хаб: выбор отдельной игры (режима). FruitSea остаётся
/// приключенческим режимом; остальные — отдельные игры со своими правилами.
final class HubView: UIView {
    var onSelect: ((GameMode) -> Void)?
    var onCancel: (() -> Void)?
    var showsContinueButton: Bool = true {
        didSet { continueButton.isHidden = !showsContinueButton }
    }

    private let card = UIView()
    private let scroll = UIScrollView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var buttons: [UIButton] = []
    private let continueButton = UIButton(type: .system)
    private var subtitleLabels: [UILabel] = []

    private struct CardInfo {
        var mode: GameMode
        var icon: String
        var title: String
        var subtitle: String
    }

    private let cards: [CardInfo] = [
        CardInfo(mode: .adventure, icon: "🌊", title: "Приключения FruitSea",
                 subtitle: "Острова, квесты, босс и свои способности"),
        CardInfo(mode: .flight, icon: "✈️", title: "Леталка: Истребитель",
                 subtitle: "Полёты, кольца, пулемёт и ракеты"),
        CardInfo(mode: .race, icon: "🏁", title: "Гонки: Истребитель",
                 subtitle: "Тайм-трайал по кольцам: кто быстрее"),
        CardInfo(mode: .build, icon: "🧱", title: "Воксель-стройка",
                 subtitle: "Ставь и убирай блоки, строй что хочешь"),
        CardInfo(mode: .survival, icon: "🌲", title: "Выживание",
                 subtitle: "Дни и ночи, еда и стройка убежища"),
        CardInfo(mode: .horror, icon: "👻", title: "Хоррор: Души",
                 subtitle: "Ночь, туман, фонарь и призраки"),
        CardInfo(mode: .arena, icon: "⚔️", title: "Арена PvE / PvP",
                 subtitle: "Волны врагов и дуэль с ботом-стрелком")
    ]

    init() {
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = UIColor.black.withAlphaComponent(0.45)
        card.backgroundColor = UIColor(red: 0.07, green: 0.08, blue: 0.12, alpha: 0.95)
        card.layer.cornerRadius = 18
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        addSubview(card)

        titleLabel.text = "🎮 ХАБ ИГР"
        titleLabel.textColor = .white
        titleLabel.font = UIFont.boldSystemFont(ofSize: 24)
        titleLabel.textAlignment = .center
        card.addSubview(titleLabel)

        subtitleLabel.text = "Выбери отдельную игру"
        subtitleLabel.textColor = UIColor(white: 1, alpha: 0.65)
        subtitleLabel.font = UIFont.systemFont(ofSize: 14)
        subtitleLabel.textAlignment = .center
        card.addSubview(subtitleLabel)

        scroll.showsVerticalScrollIndicator = false
        card.addSubview(scroll)

        continueButton.setTitle("▶ Продолжить игру", for: .normal)
        continueButton.setTitleColor(.white, for: .normal)
        continueButton.titleLabel?.font = UIFont.boldSystemFont(ofSize: 16)
        continueButton.backgroundColor = UIColor(red: 0.20, green: 0.55, blue: 0.35, alpha: 0.9)
        continueButton.layer.cornerRadius = 14
        continueButton.addAction(UIAction { [weak self] _ in
            self?.onCancel?()
        }, for: .touchUpInside)
        card.addSubview(continueButton)

        for info in cards {
            let button = UIButton(type: .system)
            button.setTitle("\(info.icon) \(info.title)", for: .normal)
            button.setTitleColor(.white, for: .normal)
            button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 17)
            button.backgroundColor = UIColor(white: 1, alpha: 0.08)
            button.layer.cornerRadius = 14
            button.layer.borderWidth = 1
            button.layer.borderColor = UIColor.white.withAlphaComponent(0.22).cgColor
            let mode = info.mode
            button.addAction(UIAction { [weak self] _ in
                self?.onSelect?(mode)
            }, for: .touchUpInside)
            scroll.addSubview(button)
            buttons.append(button)

            let subtitle = UILabel()
            subtitle.text = info.subtitle
            subtitle.textColor = UIColor(white: 1, alpha: 0.65)
            subtitle.font = UIFont.systemFont(ofSize: 12.5)
            subtitle.textAlignment = .center
            subtitle.isUserInteractionEnabled = false
            button.addSubview(subtitle)
            subtitleLabels.append(subtitle)
        }
    }

    func updateCardText(mode: GameMode, subtitle: String) {
        guard let idx = cards.firstIndex(where: { $0.mode == mode }),
              subtitleLabels.indices.contains(idx) else { return }
        subtitleLabels[idx].text = subtitle
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = min(CGFloat(430), bounds.width - 24)
        let h = min(CGFloat(560), bounds.height - 24)
        card.frame = CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
        titleLabel.frame = CGRect(x: 16, y: 14, width: w - 32, height: 32)
        subtitleLabel.frame = CGRect(x: 16, y: 48, width: w - 32, height: 20)
        scroll.frame = CGRect(x: 0, y: 76, width: w, height: h - 76 - 64)
        continueButton.frame = CGRect(x: 16, y: h - 58, width: w - 32, height: 48)
        var y: CGFloat = 4
        for (i, button) in buttons.enumerated() {
            button.frame = CGRect(x: 16, y: y, width: w - 32, height: 64)
            if subtitleLabels.indices.contains(i) {
                subtitleLabels[i].frame = CGRect(x: 12, y: 40, width: w - 32 - 24, height: 18)
            }
            y += 72
        }
        scroll.contentSize = CGSize(width: w, height: y + 4)
    }
}
