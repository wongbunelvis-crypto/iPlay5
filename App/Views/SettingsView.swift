import AVFoundation
import CoreHaptics
import SwiftUI

/// Stream settings, shared by the main settings sheet and the in-stream menu.
struct StreamSettingsForm: View {
	@Binding var settings: StreamSettings
	/// Set when the video and network settings shown are this console's own
	var customConsoleName: String?
	/// Overrides the bitrate slider's label, e.g. while streaming on a network with a learned bitrate
	var bitrateTitle: String?
	var showsControllerTest = false
	/// While streaming: called with true when the controller test opens, so the
	/// stream can let go of the controller, and false when it closes
	var onControllerTest: ((Bool) -> Void)?

	@Environment(BitrateMemory.self) private var bitrateMemory

	var body: some View {
		VideoSettingsSection(settings: $settings, customConsoleName: customConsoleName, bitrateTitle: bitrateTitle)

		Section {
			Toggle("自动码率", isOn: $settings.autoBitrate)
			if settings.autoBitrate && !bitrateMemory.entries.isEmpty {
				Button("清除已记住的码率", role: .destructive) { bitrateMemory.forgetAll() }
			}
		} footer: {
			Text("Remembers the bitrate that works for each console on each Wi-Fi network, so you don't have to keep tuning it. A new network starts at the starting bitrate above. It never changes mid-game.")
			Text("After a few minutes of smooth play it goes up about a fifth next time (up to 100 Mbps, or your starting bitrate if that's higher). After a session that drops video it comes down a quarter. Moving the bitrate slider while you play, or applying an Optimise connection suggestion, sets it for that network.")
		}

		Section {
			SettingsLink(title: "显示", systemImage: "tv", summary: settings.displaySummary) {
				DisplaySettingsPage(settings: $settings)
			}
			SettingsLink(title: "手柄", systemImage: "gamecontroller", summary: settings.controllerSummary) {
				ControllerSettingsPage(settings: $settings, showsControllerTest: showsControllerTest, onControllerTest: onControllerTest)
			}
			SettingsLink(title: "虚拟按键", systemImage: "hand.tap", summary: settings.virtualControlsSummary) {
				VirtualControlsSettingsPage(settings: $settings)
			}
			SettingsLink(title: "音频", systemImage: "mic", summary: settings.microphone ? "麦克风开" : "麦克风关") {
				AudioSettingsPage(settings: $settings)
			}
			SettingsLink(title: "网络", systemImage: "wifi", summary: settings.networkSummary) {
				NetworkSettingsPage(settings: $settings, customConsoleName: customConsoleName)
			}
			SettingsLink(title: "调试", systemImage: "ant", summary: settings.frameCapture ? "截帧已开" : "Off") {
				DebugSettingsPage(settings: $settings)
			}
		}
	}
}

/// One-line summaries of each settings page, shown under its row
private extension StreamSettings {
	static func summary(_ parts: [String?]) -> String {
		parts.compactMap { $0 }.joined(separator: " · ")
	}

	var displaySummary: String {
		let upscaling = upscaling.usesMetalFX && !MetalRenderer.supportsMetalFX ? UpscalingMode.sharp : upscaling
		let hasHighRefresh = UIScreen.main.maximumFramesPerSecond > 60
		return Self.summary([
			displayMode.label,
			upscaling.label,
			hasHighRefresh ? (highRefreshDisplay ? "120 Hz" : "60 Hz") : nil,
			frameGeneration ? "帧生成" : nil,
			statsMode == .off ? nil : "\(statsMode.label) stats",
		])
	}

	var controllerSummary: String {
		let gyro: String? = switch gyroAim {
		case .off: nil
		case .always: "体感瞄准：始终"
		case .holdingL2: "体感瞄准：按 L2"
		case .holdingR1: "体感瞄准：按 R1"
		}
		return Self.summary([
			rumble ? "震动开" : "震动关",
			gyro,
			selectIsTouchpad ? "Select 当作触摸板" : nil,
		])
	}

	var virtualControlsSummary: String {
		guard virtualControls != .never else { return virtualControls.label }
		return Self.summary([
			virtualControls.label,
			controlsSize.label,
			"\(Int((controlsOpacity * 100).rounded()))%",
			fixedSticks ? "固定摇杆" : nil,
		])
	}

	var networkSummary: String {
		Self.summary([
			networkSmoothing ? "平滑开" : "平滑关",
			takionV20 ? "Takion v20" : nil,
		])
	}
}

/// A row that opens a settings page. `value` sits on the right, `summary` under the title.
private struct SettingsLink<Destination: View>: View {
	let title: String
	let systemImage: String
	var value: String?
	var summary: String?
	@ViewBuilder var destination: () -> Destination

	var body: some View {
		NavigationLink(destination: destination) {
			LabeledContent {
				if let value { Text(value) }
			} label: {
				Label {
					Text(title)
					if let summary {
						Text(summary)
					}
				} icon: {
					Image(systemName: systemImage)
				}
			}
		}
	}
}

/// A slider with its title and current value above it
private struct LabeledSlider: View {
	let title: String
	@Binding var value: Double
	let range: ClosedRange<Double>
	let step: Double
	let valueText: String

	var body: some View {
		VStack(alignment: .leading) {
			HStack {
				Text(title)
				Spacer()
				Text(valueText).foregroundStyle(.secondary).monospacedDigit()
			}
			Slider(value: $value, in: range, step: step)
		}
	}
}

private extension View {
	func settingsPage(_ title: String) -> some View {
		navigationTitle(title).navigationBarTitleDisplayMode(.inline)
	}
}

private func multiplier(_ value: Double) -> String {
	"\(value.formatted(.number.precision(.fractionLength(0...2))))×"
}

/// Picture fit, upscaling, refresh rate, frame generation and stats
private struct DisplaySettingsPage: View {
	@Binding var settings: StreamSettings

	private var upscalingSelection: Binding<UpscalingMode> {
		Binding(
			get: { settings.upscaling.usesMetalFX && !MetalRenderer.supportsMetalFX ? .sharp : settings.upscaling },
			set: { settings.upscaling = $0 })
	}

	var body: some View {
		Form {
			Section {
				Picker("画面", selection: $settings.displayMode) {
					ForEach(DisplayMode.allCases) { Text($0.label).tag($0) }
				}
			} footer: {
				Text("Fit shows the whole picture, with black bars where the screen is a different shape to 16:9. Zoom fills the screen and crops the overflow.")
			}

			Section {
				Picker("超分辨率", selection: upscalingSelection) {
					ForEach(UpscalingMode.allCases.filter { !$0.usesMetalFX || MetalRenderer.supportsMetalFX }) {
						Text($0.label).tag($0)
					}
				}
			} footer: {
				if MetalRenderer.supportsMetalFX {
					Text("MetalFX Spatial enlarges the picture to the screen's resolution. MetalFX 4K enlarges it to 3840×2160 and then scales it down to the screen, which can look smoother but uses more GPU and battery.")
				}
			}

			Section {
				if UIScreen.main.maximumFramesPerSecond > 60 {
					Toggle("120 Hz screen", isOn: $settings.highRefreshDisplay)
				}
				Toggle("帧生成", isOn: $settings.frameGeneration)
			} header: {
				Text("平滑度")
			} footer: {
				if UIScreen.main.maximumFramesPerSecond > 60 {
					Text("120 Hz screen gets each frame on screen sooner, for a little more battery.")
				}
				Text("Frame generation makes an extra frame between each pair the PS5 sends, so 30 fps looks like 60 and 60 like 120, for half a frame of extra delay. 60 fps needs the 120 Hz screen. The FG button in the bottom-right corner of the stream turns it on and off.")
			}

			Section {
				Picker("状态信息", selection: $settings.statsMode) {
					ForEach(StatsMode.allCases) { Text($0.label).tag($0) }
				}
			} footer: {
				Text("状态信息显示在画面上方的黑条里。简明显示要点，高级显示全部。")
			}
		}
		.settingsPage("显示")
	}
}

/// Vibration, motion, buttons and controller tools
private struct ControllerSettingsPage: View {
	@Binding var settings: StreamSettings
	var showsControllerTest: Bool
	var onControllerTest: ((Bool) -> Void)?
	private static let deviceHasHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics

	var body: some View {
		Form {
			Section {
				NavigationLink { ControlsGuideView() } label: {
					Label("操作说明", systemImage: "book")
				}
				if showsControllerTest {
					ControllerTestLink(onActiveChange: onControllerTest) {
						Label("手柄测试", systemImage: "dot.radiowaves.left.and.right")
					}
				}
			} footer: {
				Text("串流时长按 Select + Start 一秒就能开菜单。")
			}

			Section {
				Toggle("震动", isOn: $settings.rumble)
				Picker("手柄震动强度", selection: $settings.controllerVibration) {
					ForEach(ControllerVibration.allCases) { Text($0.label).tag($0) }
				}
				.disabled(!settings.rumble)
				LabeledSlider(title: "震动刷新率", value: $settings.controllerRumbleRate, range: 10...100, step: 5,
					valueText: settings.controllerRumbleRate >= 100 ? "不限" : "\(Int(settings.controllerRumbleRate)) per second")
					.disabled(!settings.rumble)
				Toggle("震动兼容模式", isOn: $settings.rumbleCompatibility)
					.disabled(!settings.rumble)
				LabeledSlider(title: "轻微触觉过滤", value: $settings.hapticsCutoff, range: 0...10, step: 0.5,
					valueText: settings.hapticsCutoff <= 0 ? "Off" : "\(settings.hapticsCutoff.formatted(.number.precision(.fractionLength(0...1))))%")
					.disabled(!settings.rumble)
				// iPads have no vibration motor
				if Self.deviceHasHaptics {
					Picker("手机震动", selection: $settings.phoneHaptics) {
						ForEach(PhoneHaptics.allCases) { Text($0.label).tag($0) }
					}
					.disabled(!settings.rumble)
				}
			} header: {
				Text("震动")
			} footer: {
				if Self.deviceHasHaptics {
					Text("Rumble turns all vibration on or off. Controller vibration sets how strongly a controller's motors play it. Phone haptics sets how strongly the phone itself vibrates, which it does with virtual controls or a controller that has no motors (like a Backbone).")
				} else {
					Text("震动开关决定手柄震不震；手柄震动强度决定马达力度。")
				}
				Text("Rumble updates limits how often vibration changes are sent to a wireless controller. They share its Bluetooth connection with your button presses, so too many can make the controls stop responding for a moment during heavy vibration. Lower it if that happens, raise it if vibration feels less detailed.")
				Text("Rumble compatibility mode drives both grips together as one motor and keeps it running instead of stopping and starting it. Try it if your controls still freeze during vibration. Left and right rumble feel the same with it on.")
				Text("Faint haptics cutoff ignores DualSense haptics quieter than this share of full strength, so faint textures don't become a constant buzz. Lower it if gentle effects, like a boat or car engine, don't vibrate at all. Raise it if the controller or phone buzzes when nothing is happening.")
			}

			Section {
				Toggle("\(DeviceLayout.isPad ? "iPad" : "手机") gyro for motion controls", isOn: $settings.phoneMotion)
				SettingsLink(title: "Gyro aiming", systemImage: "scope", value: settings.gyroAim.label) {
					GyroAimSettingsPage(settings: $settings)
				}
			} header: {
				Text("体感")
			} footer: {
				Text("Controllers with a gyro (DualSense, DualShock 4, GameSir G8+ in its iOS mode) send their own motion. The \(DeviceLayout.deviceNoun)'s gyro covers virtual controls and controllers without motion sensors, like a Backbone.")
			}

			Section {
				Toggle("Select 键当作触摸板点击", isOn: $settings.selectIsTouchpad)
				if HomeButtonSetting.isSupported {
					Button("Home 键设置") { HomeButtonSetting.openSettings() }
				}
			} header: {
				Text("Buttons")
			} footer: {
				if HomeButtonSetting.isSupported {
					Text("Home Button Settings opens the iOS setting for what your controller's Home button does in apps. Let apps use it and Home opens the PS5 menu, otherwise iOS opens its Game Overlay. Open it with your controller connected.")
				}
			}
		}
		.settingsPage("手柄")
	}
}

/// Turning controller (or phone) motion into right stick movement, and tuning it to the game
private struct GyroAimSettingsPage: View {
	@Binding var settings: StreamSettings

	var body: some View {
		Form {
			Section {
				Picker("Gyro aiming", selection: $settings.gyroAim) {
					ForEach(GyroAimMode.allCases) { Text($0.label).tag($0) }
				}
			} footer: {
				Text("Turns the controller's motion (or the phone's, if the controller has none) into right stick movement, on top of the stick itself, and stops sending motion to the game.")
			}

			if settings.gyroAim != .off {
				Section {
					Picker("左右转向方式", selection: $settings.gyroAimTurning) {
						ForEach(GyroAimTurning.allCases) { Text($0.label).tag($0) }
					}
					LabeledSlider(title: "体感灵敏度", value: $settings.gyroAimSensitivity, range: 0.25...3, step: 0.05,
						valueText: multiplier(settings.gyroAimSensitivity))
					LabeledSlider(title: "上下速度", value: $settings.gyroAimVerticalScale, range: 0.5...3, step: 0.05,
						valueText: multiplier(settings.gyroAimVerticalScale))
					Toggle("反转体感上下", isOn: $settings.gyroAimInvertY)
				} header: {
					Text("瞄准")
				} footer: {
					Text("Tilt like a steering wheel or turn left and right to look around (Look left/right by picks which), and tip the top towards or away from you to look up and down.")
					Text("上下速度让上下转视角比左右快，因为多数游戏上下转得慢。")
				}

				Section {
					LabeledSlider(title: "游戏死区", value: $settings.gyroAimDeadzone, range: 0...0.4, step: 0.01,
						valueText: "\(Int((settings.gyroAimDeadzone * 100).rounded()))%")
					Toggle("分方向死区", isOn: $settings.gyroAimPerAxisDeadzone)
				} header: {
					Text("跟随游戏")
				} footer: {
					Text("Game dead zone is how much stick movement the game ignores. Raise it until small, slow movements move the camera, and lower it if the camera creeps when you're nearly still.")
					Text("Dead zone per direction pushes left/right and up/down past the dead zone separately, so the small part of a diagonal correction isn't lost. Try it if slight up/down adjustments get ignored while moving sideways, or the other way round.")
				}

				Section {
					LabeledSlider(title: "微调增强", value: $settings.gyroAimResponseCurve, range: 1...3, step: 0.1,
						valueText: settings.gyroAimResponseCurve.formatted(.number.precision(.fractionLength(1))))
				} footer: {
					Text("Undoes games slowing down small stick movements. Raise it if small corrections feel sluggish, lower it if they overshoot. 1 turns it off.")
				}
			}
		}
		.settingsPage("体感瞄准")
	}
}

/// On-screen controls
private struct VirtualControlsSettingsPage: View {
	@Binding var settings: StreamSettings

	var body: some View {
		Form {
			Section {
				Picker("显示", selection: $settings.virtualControls) {
					ForEach(VirtualControlsMode.allCases) { Text($0.label).tag($0) }
				}
			} footer: {
				Text("没连手柄时自动显示虚拟按键。")
			}

			if settings.virtualControls != .never {
				Section {
					Picker("大小", selection: $settings.controlsSize) {
						ForEach(ControlsSize.allCases) { Text($0.label).tag($0) }
					}
					LabeledSlider(title: "不透明度", value: $settings.controlsOpacity, range: 0.2...1, step: 0.05,
						valueText: "\(Int((settings.controlsOpacity * 100).rounded()))%")
				}

				Section {
					Toggle("固定摇杆", isOn: $settings.fixedSticks)
				} footer: {
					Text("Sticks normally start wherever your thumb lands in the lower half. Fixed sticks stay in one spot on each side instead, and a touch near one moves it straight away.")
				}
			}
		}
		.settingsPage("Virtual Controls")
	}
}

/// Microphone for game and party chat
private struct AudioSettingsPage: View {
	@Binding var settings: StreamSettings
	@State private var micDenied = AVAudioApplication.shared.recordPermission == .denied

	var body: some View {
		Form {
			Section {
				Toggle("麦克风", isOn: $settings.microphone)
					.onChange(of: settings.microphone) { _, on in
						guard on else { return }
						AVAudioApplication.requestRecordPermission { granted in
							DispatchQueue.main.async {
								micDenied = !granted
								if !granted { settings.microphone = false }
							}
						}
					}
			} footer: {
				if micDenied {
					Text("iPlay5 doesn't have access to the microphone. Turn it on in Settings › Apps › iPlay5.")
				}
				Text("Sends your voice to the PS5 for game and party chat. Tap the mic button in the bottom-left corner of the stream to mute it.")
				Text("On the phone's speaker, echo cancellation stops your party hearing the game. With AirPods or other Bluetooth headphones the phone's mic is used, unless you're on iOS 26 with AirPods that support high-quality recording.")
			}
			Section {
				Toggle("后台继续串流", isOn: $settings.backgroundAudio)
			} footer: {
				Text("The game audio keeps playing when you switch to another app, and the stream stays connected for as long as you're away. The picture and controller pause, and the microphone is muted until you come back.")
				Text("When it's off, or another app starts playing audio, iOS only gives iPlay5 about 30 seconds before it disconnects. It reconnects when you come back.")
			}
		}
		.settingsPage("音频")
	}
}

private struct NetworkSettingsPage: View {
	@Binding var settings: StreamSettings
	var customConsoleName: String?

	var body: some View {
		Form {
			NetworkSettingsSections(settings: $settings, customConsoleName: customConsoleName)
		}
		.settingsPage("网络")
	}
}

private struct DebugSettingsPage: View {
	@Binding var settings: StreamSettings

	var body: some View {
		Form {
			Section {
				Toggle("截帧按钮", isOn: $settings.frameCapture)
			} footer: {
				Text("Adds a button at the bottom left of the stream that saves the last couple of seconds of frames, real and generated, to \(DeviceLayout.filesLocation) › Frame captures. Uses up to about 800 MB of memory while on.")
			}
		}
		.settingsPage("调试")
	}
}

/// Resolution, frame rate, bitrate, codec and HDR. A console can have its own.
struct VideoSettingsSection: View {
	@Binding var settings: StreamSettings
	var customConsoleName: String?
	var bitrateTitle: String?

	var body: some View {
		Section {
			Picker("分辨率", selection: $settings.resolution) {
				ForEach(StreamResolution.allCases) { Text($0.label).tag($0) }
			}
			Picker("帧率", selection: $settings.fps) {
				Text("60 fps").tag(60)
				Text("30 fps").tag(30)
			}
			VStack(alignment: .leading) {
				HStack {
					Text(bitrateTitle ?? (settings.autoBitrate ? "起始码率" : "码率"))
					Spacer()
					Text("\(settings.bitrateMbps) Mbps").foregroundStyle(.secondary).monospacedDigit()
				}
				Slider(value: Binding(get: { Double(settings.bitrateMbps) }, set: { settings.bitrateMbps = Int($0) }), in: 5...200, step: 5)
			}
			Picker("编码", selection: $settings.codec) {
				ForEach(VideoCodecChoice.allCases) { Text($0.label).tag($0) }
			}
			.disabled(settings.hdr)
			Toggle("HDR", isOn: $settings.hdr)
		} header: {
			Text(customConsoleName.map { "Video for \($0)" } ?? "Video")
		} footer: {
			Text("PS5 Remote Play tops out at 1080p60. HDR needs H.265 and HDR turned on in the PS5's video output settings. Changing these reconnects the stream.")
			Text("The PS5 may cap the bitrate below what you ask for, so watch the stats overlay. Above 100 Mbps needs a strong connection (ideally the PS5 on Ethernet and 5 GHz or 6 GHz Wi-Fi) or you may see stutter.")
			if customConsoleName == nil {
				Text("想给某台主机单独设画质和网络，在列表里左滑它，再点设置。")
			}
		}
	}
}

/// Network smoothing and Takion v20. A console can have its own.
struct NetworkSettingsSections: View {
	@Binding var settings: StreamSettings
	var customConsoleName: String?

	var body: some View {
		Section {
			Toggle("平滑网络卡顿", isOn: $settings.networkSmoothing)
		} header: {
			Text(customConsoleName.map { "Network for \($0)" } ?? "网络")
		} footer: {
			Text("For Wi-Fi that stutters. Waits a little longer for late video, keeps the picture moving (briefly smeared) instead of freezing when a frame is lost, and evens out uneven frames by holding one or two back. That adds up to about 17 ms per frame held, only while the network is acting up, and goes back to normal once it's calm. The stats overlay shows what it's doing. Changing this reconnects the stream.")
		}

		Section {
			Toggle("Takion v20 协议", isOn: $settings.takionV20)
		} footer: {
			Text("Offers the PS5 the newer stream protocol that recent official apps use. The PS5 decides; if it doesn't answer, the stream stays on the usual protocol. There's no measured latency gain yet, so compare with it off. The stats overlay shows which one is in use. Changing this reconnects the stream.")
		}
	}
}

/// A console's own video and network settings, for when it's on a different
/// connection to the others (e.g. one on Ethernet, one on Wi-Fi)
struct ConsoleSettingsView: View {
	let consoleID: UUID

	@Environment(ConsoleStore.self) private var consoles
	@Environment(SettingsStore.self) private var store
	@Environment(\.dismiss) private var dismiss
	/// Saved when editing ends rather than per keystroke, so the status poller
	/// doesn't restart for every character
	@State private var remoteHost = ""

	private var console: Console? { consoles.consoles.first { $0.id == consoleID } }

	private func saveRemoteHost() {
		guard var console else { return }
		let trimmed = remoteHost.trimmingCharacters(in: .whitespacesAndNewlines)
		let value = trimmed.isEmpty ? nil : trimmed
		guard value != console.remoteHost else { return }
		console.remoteHost = value
		consoles.update(console)
	}

	private var custom: Binding<Bool> {
		Binding(
			get: { console?.customSettings != nil },
			set: { on in
				guard var console else { return }
				// Start from the shared settings, so turning it on changes nothing until you edit
				console.customSettings = on ? store.settings.connection : nil
				consoles.update(console)
			})
	}

	/// The shared settings with this console's video and network settings on top.
	/// Edits only keep the video and network part.
	private var settings: Binding<StreamSettings> {
		Binding(
			get: { store.settings.applying(console?.customSettings) },
			set: { new in
				guard var console, console.customSettings != nil else { return }
				console.customSettings = new.connection
				consoles.update(console)
			})
	}

	var body: some View {
		NavigationStack {
			Form {
				if let console {
					Section {
						TextField("IP 地址或主机名", text: $remoteHost)
							.keyboardType(.URL)
							.textInputAutocapitalization(.never)
							.autocorrectionDisabled()
							.submitLabel(.done)
							.onSubmit(saveRemoteHost)
					} header: {
						Text("外网地址")
					} footer: {
						Text("For playing away from home without PSN. When \(console.name) isn't found on the local network, the app uses this address instead, such as your home's public IP or a dynamic DNS name. Your router needs to forward TCP 9295 and UDP 9295, 9296, 9297 and 9302 to \(console.name), which should have a reserved local IP. IPv4 only.")
					}
					Section {
						Toggle("自定义设置", isOn: custom)
					} footer: {
						Text("Give \(console.name) its own video and network settings, for example when it's on Ethernet and your other console is on Wi-Fi. Display and controller settings are always shared. While you play \(console.name), changes to video and network settings in the stream menu are saved here.")
					}
					if console.customSettings != nil {
						VideoSettingsSection(settings: settings, customConsoleName: console.name)
						NetworkSettingsSections(settings: settings, customConsoleName: console.name)
					}
				}
			}
			.navigationTitle(console?.name ?? "主机")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
			}
		}
		.onAppear { remoteHost = console?.remoteHost ?? "" }
		.onDisappear(perform: saveRemoteHost)
	}
}

struct SettingsView: View {
	@Environment(SettingsStore.self) private var store
	@Environment(\.dismiss) private var dismiss

	var body: some View {
		@Bindable var store = store
		NavigationStack {
			Form {
				StreamSettingsForm(settings: $store.settings, showsControllerTest: true)
				HelpSection()
				AboutSection()
			}
			.navigationTitle("设置")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
			}
		}
	}
}

/// Share diagnostics and report a problem, in Settings and the in-stream menu
struct HelpSection: View {
	@Environment(SettingsStore.self) private var store
	@Environment(ConsoleStore.self) private var consoles
	@State private var isPreparingDiagnostics = false
	@State private var showDiagnosticsError = false
	@State private var anchor = PresentationAnchor.Box()

	var body: some View {
		Section {
			Button {
				isPreparingDiagnostics = true
			} label: {
				if isPreparingDiagnostics {
					ProgressView("正在准备诊断信息…")
				} else {
					Label("分享诊断信息", systemImage: "ladybug")
				}
			}
			.disabled(isPreparingDiagnostics)
			.background(PresentationAnchor(box: anchor))
			Link(destination: URL(string: "https://github.com/reefbarman/iPlay5/issues/new")!) {
				Label("到 GitHub 反馈问题", systemImage: "exclamationmark.bubble")
			}
		} header: {
			Text("帮助")
		} footer: {
			Text("The report has your phone model, screen details, settings and the app's logs since it was opened. IP addresses, keys, account IDs and console names are removed. Share it before closing the app, so the logs still cover the problem.")
		}
		.task(id: isPreparingDiagnostics) {
			guard isPreparingDiagnostics else { return }
			await prepareDiagnostics()
		}
		.alert("无法准备诊断信息", isPresented: $showDiagnosticsError) {
			Button("好", role: .cancel) {}
		} message: {
			Text("再试一次分享诊断信息。")
		}
	}

	private func prepareDiagnostics() async {
		let report = DiagnosticsReport(
			consoleNames: consoles.consoles.map(\.name),
			settings: store.settings,
			remoteAddresses: consoles.consoles.compactMap(\.remoteAddress)
		)
		do {
			let url = try await report.writeFile()
			guard !Task.isCancelled else { return }
			if !presentShareSheet(url) { showDiagnosticsError = true }
		} catch {
			guard !Task.isCancelled else { return }
			showDiagnosticsError = true
		}
		isPreparingDiagnostics = false
	}

	/// Presented with UIKit rather than `.sheet`: a sheet attached to a Form row closes
	/// again as soon as the row redraws (the button's label changes back right after)
	private func presentShareSheet(_ url: URL) -> Bool {
		guard let view = anchor.view, var top = view.window?.rootViewController else { return false }
		while let presented = top.presentedViewController, !presented.isBeingDismissed { top = presented }
		let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
		controller.popoverPresentationController?.sourceView = view
		controller.popoverPresentationController?.sourceRect = view.bounds
		top.present(controller, animated: true)
		return true
	}
}

/// A plain UIKit view behind a SwiftUI control, to present UIKit sheets from the
/// control's own window (the Duo can show two) and anchor popovers on iPad
private struct PresentationAnchor: UIViewRepresentable {
	final class Box {
		weak var view: UIView?
	}

	let box: Box

	func makeUIView(context: Context) -> UIView {
		let view = UIView()
		view.isUserInteractionEnabled = false
		box.view = view
		return view
	}

	func updateUIView(_ view: UIView, context: Context) {
		box.view = view
	}
}
