import SwiftUI

struct AddConsoleView: View {
	@Environment(ConsoleStore.self) private var store
	@Environment(\.dismiss) private var dismiss

	@AppStorage("lastPSNAccountID") private var accountID = ""
	@State private var discovery = LANDiscovery()
	@State private var selectedID: String?
	@State private var manualEntry = false
	@State private var manualHost = ""
	@State private var manualPS5 = true
	@State private var editingAccountID = false
	@State private var showingSignIn = false
	@State private var pin = ""
	@State private var registering = false
	@State private var error: String?

	var body: some View {
		NavigationStack {
			Form {
				consoleSection
				accountSection

				Section {
					TextField("8-digit PIN", text: $pin)
						.keyboardType(.numberPad)
						.font(.body.monospaced())
				} header: {
					Text("链接码")
				} footer: {
					Text("PS5 上：设定 › 系统 › 远程游玩 › 链接设备。")
				}

				if let error {
					Section { Text(error).foregroundStyle(.red) }
				}
			}
			.navigationTitle("添加主机")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
				ToolbarItem(placement: .confirmationAction) {
					if registering {
						ProgressView()
					} else {
						Button("链接") { Task { await register() } }
							.disabled(!canSubmit)
					}
				}
			}
			.sheet(isPresented: $showingSignIn) {
				PSNSignInView { id in
					accountID = id
					editingAccountID = false
				}
			}
		}
		.onAppear { discovery.start() }
		.onDisappear { discovery.stop() }
		.onChange(of: discovery.consoles) { _, consoles in
			// Pick the only console automatically
			if selectedID == nil, !manualEntry, consoles.count == 1 { selectedID = consoles[0].id }
		}
	}

	// MARK: Console

	@ViewBuilder private var consoleSection: some View {
		Section {
			if !manualEntry {
				if discovery.consoles.isEmpty {
					HStack(spacing: 10) {
						ProgressView()
						Text("正在搜索主机…").foregroundStyle(.secondary)
					}
				}
				ForEach(discovery.consoles) { console in
					Button {
						selectedID = console.id
					} label: {
						HStack {
							VStack(alignment: .leading, spacing: 2) {
								Text(console.name.isEmpty ? "PlayStation" : console.name).foregroundStyle(.primary)
								Text("\(console.host) · \(stateText(console))").font(.caption).foregroundStyle(.secondary)
							}
							Spacer()
							if selectedID == console.id {
								Image(systemName: "checkmark").foregroundStyle(.tint)
							}
						}
					}
				}
			} else {
				TextField("IP 地址，例如 192.168.1.50", text: $manualHost)
					.keyboardType(.numbersAndPunctuation)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
				Toggle("PS5", isOn: $manualPS5)
			}
			Button(manualEntry ? "改为搜索整个网络" : "手动输入 IP 地址") {
				manualEntry.toggle()
			}
			.font(.callout)
		} header: {
			Text("主机")
		} footer: {
			Text(manualEntry
				? "在 PS5 的 设定 › 系统 › 系统软件 › 主机信息 里能看到。"
				: "PS5 要开着，或待机且已启用远程游玩，并且和手机在同一个 Wi-Fi。")
		}
	}

	private func stateText(_ console: DiscoveredConsole) -> String {
		switch console.state {
		case .ready: "On"
		case .standby: "待机模式"
		case .unknown: "Unknown"
		}
	}

	private var selectedConsole: DiscoveredConsole? {
		discovery.consoles.first { $0.id == selectedID }
	}

	private var target: (host: String, ps5: Bool)? {
		if manualEntry {
			let host = manualHost.trimmingCharacters(in: .whitespaces)
			return host.isEmpty ? nil : (host, manualPS5)
		}
		return selectedConsole.map { ($0.host, $0.ps5) }
	}

	// MARK: Account

	@ViewBuilder private var accountSection: some View {
		Section {
			if accountID.isEmpty || editingAccountID {
				Button {
					showingSignIn = true
				} label: {
					Label("登录 PSN", systemImage: "person.crop.circle")
				}
				TextField("或直接粘贴，例如 AbCdEfGhIjk=", text: $accountID)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					.font(.body.monospaced())
			} else {
				HStack {
					Text(accountID).font(.body.monospaced())
					Spacer()
					Button("更改") { editingAccountID = true }.font(.callout)
				}
			}
		} header: {
			Text("PSN account")
		} footer: {
			Text("登录只是为了查出账号 ID，PS5 配对时需要它。密码和登录信息不会被保存。")
		}
	}

	// MARK: Register

	private var canSubmit: Bool {
		target != nil && !accountID.isEmpty && pin.count == 8 && UInt32(pin) != nil
	}

	@MainActor
	private func register() async {
		guard let pinValue = UInt32(pin), let target else { return }
		registering = true
		error = nil
		do {
			let registered = try await Registrar.register(host: target.host, ps5: target.ps5, psnAccountIDBase64: accountID, pin: pinValue)
			store.add(registered.console(host: target.host))
			dismiss()
		} catch {
			self.error = error.localizedDescription
		}
		registering = false
	}
}
