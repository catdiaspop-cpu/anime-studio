import MetalKit
import UIKit

final class GameViewController: UIViewController {
    private var renderer: Renderer?
    private var metalView: MTKView?

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let device = MTLCreateSystemDefaultDevice() else {
            view.backgroundColor = .black
            return
        }

        let metalView = MTKView(frame: view.bounds, device: device)
        metalView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        metalView.clearColor = MTLClearColor(red: 0.55, green: 0.75, blue: 0.95, alpha: 1.0)
        metalView.preferredFramesPerSecond = 60

        let renderer = Renderer(device: device)
        metalView.delegate = renderer
        self.renderer = renderer
        self.metalView = metalView
        view.addSubview(metalView)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        metalView.addGestureRecognizer(pan)
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: view)
        renderer?.addCameraDelta(dx: Float(translation.x), dy: Float(translation.y))
        gesture.setTranslation(.zero, in: view)
    }
}
