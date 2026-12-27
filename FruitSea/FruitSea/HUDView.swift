import UIKit

final class HUDView: UIView {
    private let levelLabel = UILabel()
    private let moneyLabel = UILabel()
    private let gemsLabel = UILabel()
    private let questLabel = UILabel()
    private let hpBar = UIProgressView(progressViewStyle: .bar)
    private let xpBar = UIProgressView(progressViewStyle: .bar)
    private let hurtView = UIView()
    private let panelView = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        isUserInteractionEnabled = false
        hurtView.backgroundColor = UIColor(red: 0.8, green: 0, blue: 0, alpha: 0)
        hurtView.isUserInteractionEnabled = false
        addSubview(hurtView)
        panelView.backgroundColor = UIColor.black.withAlphaComponent(0.28)
        panelView.layer.cornerRadius = 12
        panelView.isUserInteractionEnabled = false
        addSubview(panelView)

        for label in [levelLabel, moneyLabel, gemsLabel, questLabel] {
            label.textColor = .white
            label.font = UIFont.boldSystemFont(ofSize: 15)
            label.shadowColor = UIColor.black.withAlphaComponent(0.7)
            label.shadowOffset = CGSize(width: 1, height: 1)
            addSubview(label)
        }
        questLabel.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        questLabel.numberOfLines = 2
        questLabel.backgroundColor = UIColor.black.withAlphaComponent(0.3)
        questLabel.layer.cornerRadius = 8
        questLabel.clipsToBounds = true

        hpBar.trackTintColor = UIColor(white: 0, alpha: 0.35)
        hpBar.progressTintColor = UIColor(red: 0.35, green: 0.9, blue: 0.4, alpha: 1)
        xpBar.trackTintColor = UIColor(white: 0, alpha: 0.35)
        xpBar.progressTintColor = UIColor(red: 0.45, green: 0.75, blue: 1.0, alpha: 1)
        addSubview(hpBar)
        addSubview(xpBar)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        hurtView.frame = bounds
        let top = safeAreaInsets.top + 10
        panelView.frame = CGRect(x: 8, y: top - 6, width: 312, height: 150)
        levelLabel.frame = CGRect(x: 16, y: top, width: 240, height: 22)
        moneyLabel.frame = CGRect(x: 16, y: top + 24, width: 240, height: 20)
        gemsLabel.frame = CGRect(x: 16, y: top + 45, width: 280, height: 20)
        hpBar.frame = CGRect(x: 16, y: top + 70, width: 180, height: 10)
        xpBar.frame = CGRect(x: 16, y: top + 84, width: 180, height: 8)
        questLabel.frame = CGRect(x: 16, y: top + 98, width: 300, height: 36)
    }

    func update(stats: PlayerStats, hp: Float, maxHp: Float, quest: String, hurt: Float) {
        levelLabel.text = "Уровень \(stats.level)   •   💀 \(stats.kills)"
        moneyLabel.text = "🪙 \(stats.money)"
        gemsLabel.text = "💎 \(stats.gems)   ⚔️ Мастерство \(stats.mastery)"
        questLabel.text = quest
        let frac = maxHp > 0 ? hp / maxHp : 0
        hpBar.setProgress(min(1, max(0, frac)), animated: false)
        if frac > 0.5 {
            hpBar.progressTintColor = UIColor(red: 0.35, green: 0.9, blue: 0.4, alpha: 1)
        } else if frac > 0.25 {
            hpBar.progressTintColor = UIColor(red: 0.95, green: 0.8, blue: 0.25, alpha: 1)
        } else {
            hpBar.progressTintColor = UIColor(red: 0.95, green: 0.3, blue: 0.25, alpha: 1)
        }
        xpBar.setProgress(Float(stats.xp) / Float(max(1, stats.xpNext)), animated: false)
        hurtView.backgroundColor = UIColor(
            red: 0.8, green: 0, blue: 0,
            alpha: CGFloat(min(0.35, max(0, hurt) * 0.35))
        )
    }
}
