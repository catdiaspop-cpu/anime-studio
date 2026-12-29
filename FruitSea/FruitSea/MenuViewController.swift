import UIKit

/// Главное меню: выбор отдельной игры. Каждая игра открывается отдельным
/// экраном (GameViewController) со своим экземпляром мира — режимы
/// полностью изолированы и больше не смешиваются в одном экране.
final class MenuViewController: UIViewController {
    private let hubView = HubView()
    private let titleLabel = UILabel()
    private var gradient: CAGradientLayer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.05, green: 0.08, blue: 0.16, alpha: 1)

        let grad = CAGradientLayer()
        grad.colors = [
            UIColor(red: 0.05, green: 0.08, blue: 0.16, alpha: 1).cgColor,
            UIColor(red: 0.10, green: 0.17, blue: 0.30, alpha: 1).cgColor,
            UIColor(red: 0.04, green: 0.10, blue: 0.15, alpha: 1).cgColor
        ]
        grad.frame = view.bounds
        view.layer.addSublayer(grad)
        gradient = grad

        titleLabel.text = "🌊 FRUITSEA"
        titleLabel.font = UIFont.boldSystemFont(ofSize: 36)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        view.addSubview(titleLabel)

        hubView.backgroundColor = .clear
        hubView.showsContinueButton = false
        hubView.onSelect = { [weak self] mode in
            guard let self = self else { return }
            let gameVC = GameViewController(mode: mode)
            self.navigationController?.pushViewController(gameVC, animated: true)
        }
        view.addSubview(hubView)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        gradient?.frame = view.bounds
        let w = view.bounds.width
        let top = view.safeAreaInsets.top
        titleLabel.frame = CGRect(x: 0, y: top + 10, width: w, height: 48)
        hubView.frame = CGRect(x: 0, y: top + 62, width: w, height: view.bounds.height - top - 62)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.isNavigationBarHidden = true
        let raceBest = UserDefaults.standard.float(forKey: "fruitsea_race_best_v1")
        if raceBest > 0 {
            hubView.updateCardText(mode: .race, subtitle: "Рекорд: \(String(format: "%.1f", raceBest))с · кто быстрее")
        }
        let survBest = UserDefaults.standard.integer(forKey: "fruitsea_survival_best_days_v1")
        if survBest > 0 {
            hubView.updateCardText(mode: .survival, subtitle: "Рекорд: \(survBest) дн. пережито")
        }
        let arenaBest = UserDefaults.standard.integer(forKey: "fruitsea_arena_best_wave_v1")
        if arenaBest > 0 {
            hubView.updateCardText(mode: .arena, subtitle: "Рекорд: волна \(arenaBest) · дуэль с ботом")
        }
        let flightBest = UserDefaults.standard.integer(forKey: "fruitsea_flight_best_score_v1")
        if flightBest > 0 {
            hubView.updateCardText(mode: .flight, subtitle: "Рекорд: \(flightBest) очков · пулемёт и ракеты")
        }
    }
}
