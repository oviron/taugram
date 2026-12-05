import Cocoa
import TGUIKit
import SwiftSignalKit
import TelegramContext
import TelegramTheme
import InputDataUI
import LoomCore
import LoomUI
import LoomTelegram
import TauSettings
import TauSpeech

private struct ModelsState: Equatable {
    var selected: TauSpeechModel
    var states: [TauSpeechModel: TauSpeechModelState]
}

private func selectSpeechModel(_ model: TauSpeechModel) {
    TauSettings.shared.update { current in
        var current = current
        current.transcriptionModel = model.rawValue
        return current
    }
}

private func speechModelsRecord(_ state: ModelsState) -> Value {
    let supported = TauSpeechClient.shared.isSupported
    let rows: [Value] = TauSpeechModel.allCases.map { model in
        let modelState = state.states[model] ?? .unknown
        let installed = model == .system || modelState.installed
        let enabled = !model.isDownloadable || supported
        let selected = (!model.isDownloadable || (supported && !modelState.downloading && installed)) && state.selected == model
        return .record([
            "id": .string(model.rawValue),
            "downloadable": .bool(model.isDownloadable),
            "supported": .bool(supported),
            "installed": .bool(installed),
            "downloading": .bool(model.isDownloadable && supported && modelState.downloading),
            "progress": .int(Int((modelState.progress * 100).rounded())),
            "error": .string(modelState.error ?? ""),
            "enabled": .bool(enabled),
            "selected": .bool(selected),
            "canDelete": .bool(model.isDownloadable && modelState.installed),
        ])
    }
    return .record([
        "ready": .bool(true),
        "models": .list(rows),
    ])
}

func TauSpeechModelsController(context: any AccountContextProtocol) -> ViewController {
    guard let environment = (context as? LoomUIContextProviding)?.loomUI else {
        return ViewController()
    }
    let downloadable = TauSpeechModel.allCases.filter { $0.isDownloadable }
    let statesSignal: Signal<[TauSpeechModel: TauSpeechModelState], NoError>
    if TauSpeechClient.shared.isSupported {
        statesSignal = combineLatest(downloadable.map { model in
            TauSpeechClient.shared.state(model) |> map { (model, $0) }
        }) |> map { values in
            var result: [TauSpeechModel: TauSpeechModelState] = [:]
            for (model, state) in values {
                result[model] = state
            }
            return result
        }
    } else {
        statesSignal = .single([:])
    }
    let selectedSignal = TauSettings.shared.signal |> map { TauSpeechModel(rawValue: $0.transcriptionModel) ?? .system } |> distinctUntilChanged
    let latestStates = Atomic<[TauSpeechModel: TauSpeechModelState]>(value: [:])

    let libraries = LoomLibraries([LoomTelegramLibraries.taugram])
    libraries.implementSource("taugram.speechModels") { _, _, push in
        let signal = combineLatest(selectedSignal, statesSignal) |> map { ModelsState(selected: $0, states: $1) } |> distinctUntilChanged |> deliverOnMainQueue
        let disposable = signal.start(next: { state in
            _ = latestStates.swap(state.states)
            push(speechModelsRecord(state))
        })
        return { disposable.dispose() }
    }
    libraries.implementAction("taugram.speechTap") { args, _ in
        guard let raw = args.first?.text, let model = TauSpeechModel(rawValue: raw) else { return }
        let modelState = latestStates.with { $0[model] ?? .unknown }
        if !model.isDownloadable || modelState.installed {
            selectSpeechModel(model)
        } else if modelState.downloading {
            TauSpeechClient.shared.cancelDownload(model)
        } else {
            TauSpeechClient.shared.download(model)
        }
    }
    libraries.implementAction("taugram.speechDelete") { args, _ in
        guard let raw = args.first?.text, let model = TauSpeechModel(rawValue: raw), model.isDownloadable else { return }
        if TauSettings.shared.current.transcriptionModel == model.rawValue {
            selectSpeechModel(.system)
        }
        TauSpeechClient.shared.delete(model)
    }
    return LoomScreens.make(
        .bundled(id: "tau.speechmodels", bundle: .module),
        environment: environment,
        account: context,
        libraries: libraries
    ) ?? ViewController()
}
