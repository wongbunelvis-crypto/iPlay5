import GameController
import UIKit

/// 中文构建：原有实现依赖 iOS 27 才有的
/// `GCControllerHomeButtonSettingsManager`，需要 Xcode 27 的 SDK。
/// 普通苹果编译机上没有这份 SDK，所以换成等价接口的空实现：
/// 功能降级为「不支持在系统设置里改 Home 键行为」，
/// 用户仍然可以点画面左上角出现屏幕上的 PS 键。
enum HomeButtonSetting {
	/// 这台设备是否支持系统级的 Home 键设置
	static var isSupported: Bool { false }

	/// 系统是否把 Home 键留给自己（不让 App 拿到）
	@MainActor static var blocksApps: Bool { false }

	/// 打开系统设置里对应的页面
	@MainActor static func openSettings() {
		if let url = URL(string: UIApplication.openSettingsURLString) {
			UIApplication.shared.open(url)
		}
	}
}