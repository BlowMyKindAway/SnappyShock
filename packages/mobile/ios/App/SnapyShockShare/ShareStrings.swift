import Foundation

/// What the share extension says, in the phone's language. The extension shows at most a
/// notification or a one-button alert, so its few lines live here instead of a strings
/// table per language in the Xcode project.
struct ShareStrings {
    /// Notification body when the share opened a draft.
    let openDraft: String
    /// Notification body when every item was refused; the app names them.
    let nothingTaken: String
    /// Alert shown when notifications are off.
    let savedTitle: String
    let savedMessage: String
    /// Alert shown when notifications are off and nothing could be attached; the app
    /// names each refused item once it is opened.
    let failedTitle: String
    let failedMessage: String
    let ok: String

    static func forPreferredLanguages(_ preferences: [String] = Locale.preferredLanguages) -> ShareStrings {
        let language = Bundle.preferredLocalizations(from: Array(table.keys), forPreferences: preferences).first
        return language.flatMap { table[$0] } ?? table["en"]!
    }

    static let table: [String: ShareStrings] = [
        "en": .init(
            openDraft: "Tap to open the draft in SnapyShock",
            nothingTaken: "SnapyShock couldn't attach this. Tap to see why",
            savedTitle: "Saved to SnapyShock",
            savedMessage: "Open SnapyShock to continue in a new draft.",
            failedTitle: "Couldn't attach to SnapyShock",
            failedMessage: "Open SnapyShock to see why.",
            ok: "OK"),
        "ar": .init(
            openDraft: "اضغط لفتح المسودة في SnapyShock",
            nothingTaken: "تعذّر على SnapyShock إرفاق هذا. اضغط لمعرفة السبب",
            savedTitle: "تم الحفظ في SnapyShock",
            savedMessage: "افتح SnapyShock للمتابعة في مسودة جديدة.",
            failedTitle: "تعذّر الإرفاق في SnapyShock",
            failedMessage: "افتح SnapyShock لمعرفة السبب.",
            ok: "حسنًا"),
        "de": .init(
            openDraft: "Tippen, um den Entwurf in SnapyShock zu öffnen",
            nothingTaken: "SnapyShock konnte das nicht anhängen. Tippen für Details",
            savedTitle: "In SnapyShock gespeichert",
            savedMessage: "Öffne SnapyShock, um in einem neuen Entwurf weiterzumachen.",
            failedTitle: "Anhängen in SnapyShock fehlgeschlagen",
            failedMessage: "Öffne SnapyShock, um den Grund zu sehen.",
            ok: "OK"),
        "es": .init(
            openDraft: "Toca para abrir el borrador en SnapyShock",
            nothingTaken: "SnapyShock no pudo adjuntar esto. Toca para ver el motivo",
            savedTitle: "Guardado en SnapyShock",
            savedMessage: "Abre SnapyShock para continuar en un borrador nuevo.",
            failedTitle: "No se pudo adjuntar en SnapyShock",
            failedMessage: "Abre SnapyShock para ver el motivo.",
            ok: "OK"),
        "fr": .init(
            openDraft: "Touchez pour ouvrir le brouillon dans SnapyShock",
            nothingTaken: "SnapyShock n'a pas pu joindre ceci. Touchez pour voir pourquoi",
            savedTitle: "Enregistré dans SnapyShock",
            savedMessage: "Ouvrez SnapyShock pour continuer dans un nouveau brouillon.",
            failedTitle: "Impossible de joindre dans SnapyShock",
            failedMessage: "Ouvrez SnapyShock pour voir pourquoi.",
            ok: "OK"),
        "he": .init(
            openDraft: "הקש כדי לפתוח את הטיוטה ב-SnapyShock",
            nothingTaken: "SnapyShock לא הצליח לצרף את זה. הקש כדי לראות למה",
            savedTitle: "נשמר ב-SnapyShock",
            savedMessage: "פתח את SnapyShock כדי להמשיך בטיוטה חדשה.",
            failedTitle: "לא ניתן לצרף ב-SnapyShock",
            failedMessage: "פתח את SnapyShock כדי לראות למה.",
            ok: "אישור"),
        "ja": .init(
            openDraft: "タップしてSnapyShockで下書きを開く",
            nothingTaken: "SnapyShockに添付できませんでした。タップして理由を確認",
            savedTitle: "SnapyShockに保存しました",
            savedMessage: "SnapyShockを開くと新しい下書きで続けられます。",
            failedTitle: "SnapyShockに添付できませんでした",
            failedMessage: "SnapyShockを開いて理由を確認してください。",
            ok: "OK"),
        "ko": .init(
            openDraft: "탭하여 SnapyShock에서 초안 열기",
            nothingTaken: "SnapyShock에 첨부하지 못했습니다. 탭하여 이유 보기",
            savedTitle: "SnapyShock에 저장됨",
            savedMessage: "SnapyShock를 열어 새 초안에서 계속하세요.",
            failedTitle: "SnapyShock에 첨부하지 못했습니다",
            failedMessage: "SnapyShock를 열어 이유를 확인하세요.",
            ok: "확인"),
        "nl": .init(
            openDraft: "Tik om het concept in SnapyShock te openen",
            nothingTaken: "SnapyShock kon dit niet bijvoegen. Tik om te zien waarom",
            savedTitle: "Bewaard in SnapyShock",
            savedMessage: "Open SnapyShock om verder te gaan in een nieuw concept.",
            failedTitle: "Bijvoegen in SnapyShock mislukt",
            failedMessage: "Open SnapyShock om te zien waarom.",
            ok: "OK"),
        "pl": .init(
            openDraft: "Stuknij, aby otworzyć szkic w SnapyShock",
            nothingTaken: "SnapyShock nie mógł tego dołączyć. Stuknij, aby zobaczyć dlaczego",
            savedTitle: "Zapisano w SnapyShock",
            savedMessage: "Otwórz SnapyShock, aby kontynuować w nowym szkicu.",
            failedTitle: "Nie udało się dołączyć w SnapyShock",
            failedMessage: "Otwórz SnapyShock, aby zobaczyć dlaczego.",
            ok: "OK"),
        "pt-BR": .init(
            openDraft: "Toque para abrir o rascunho no SnapyShock",
            nothingTaken: "O SnapyShock não conseguiu anexar isto. Toque para ver o motivo",
            savedTitle: "Salvo no SnapyShock",
            savedMessage: "Abra o SnapyShock para continuar em um novo rascunho.",
            failedTitle: "Não foi possível anexar no SnapyShock",
            failedMessage: "Abra o SnapyShock para ver o motivo.",
            ok: "OK"),
        "tr": .init(
            openDraft: "Taslağı SnapyShock'da açmak için dokunun",
            nothingTaken: "SnapyShock bunu ekleyemedi. Nedenini görmek için dokunun",
            savedTitle: "SnapyShock'a kaydedildi",
            savedMessage: "Yeni bir taslakta devam etmek için SnapyShock'ı açın.",
            failedTitle: "SnapyShock'a eklenemedi",
            failedMessage: "Nedenini görmek için SnapyShock'ı açın.",
            ok: "Tamam"),
        "uk": .init(
            openDraft: "Торкніться, щоб відкрити чернетку в SnapyShock",
            nothingTaken: "SnapyShock не вдалося це прикріпити. Торкніться, щоб побачити чому",
            savedTitle: "Збережено в SnapyShock",
            savedMessage: "Відкрийте SnapyShock, щоб продовжити в новій чернетці.",
            failedTitle: "Не вдалося прикріпити в SnapyShock",
            failedMessage: "Відкрийте SnapyShock, щоб побачити чому.",
            ok: "OK"),
        "zh-Hans": .init(
            openDraft: "轻点以在 SnapyShock 中打开草稿",
            nothingTaken: "SnapyShock 无法附加此内容。轻点查看原因",
            savedTitle: "已保存到 SnapyShock",
            savedMessage: "打开 SnapyShock 以在新草稿中继续。",
            failedTitle: "无法附加到 SnapyShock",
            failedMessage: "打开 SnapyShock 查看原因。",
            ok: "好"),
        "zh-Hant": .init(
            openDraft: "點一下以在 SnapyShock 中開啟草稿",
            nothingTaken: "SnapyShock 無法附加此內容。點一下查看原因",
            savedTitle: "已儲存到 SnapyShock",
            savedMessage: "開啟 SnapyShock 以在新草稿中繼續。",
            failedTitle: "無法附加到 SnapyShock",
            failedMessage: "開啟 SnapyShock 查看原因。",
            ok: "好"),
    ]
}
