import SwiftUI
import UniformTypeIdentifiers

@main
struct RefleksyApp: App {
    var body: some Scene {
        WindowGroup { GuideView() }
    }
}

struct GuideView: View {
    @State private var isChoosingFont = false
    @State private var fontNote = "Файл TTF или OTF попадёт в буфер обмена. Потом на клавиатуре: настройки, «Темы, шрифты и цвета», «+ Из буфера»."

    private let gestures = [
        ("arrow.right", "Вправо", "пробел и исправление слова, ещё раз: точка"),
        ("arrow.left", "Влево", "стереть слово, удерживать: стирать дальше"),
        ("arrow.down", "Вниз", "следующий вариант слова или знака"),
        ("arrow.up", "Вверх", "предыдущий вариант; на своём слове: запомнить его"),
        ("shift", "На shift", "вправо: символы, вверх: язык, вниз: другая клавиатура, удержать: автокоррекция"),
        ("delete.left", "На backspace", "влево: эмодзи, вверх: новая строка, вниз: скрыть клавиатуру"),
        ("bookmark", "Удержать backspace", "ярлыки: свой текст по свайпу вниз на выбранной клавише"),
        ("rectangle.topthird.inset.filled", "Два пальца вверх или вниз", "показать или скрыть панель; по ней влево и вправо: действия и цифры"),
        ("plus", "Плюс на панели", "своя кнопка: сначала напиши текст, например email, потом нажми плюс"),
        ("arrow.up.left.and.arrow.down.right", "Удержать и вести", "двигать курсор"),
        ("repeat", "Вверх с удержанием", "печатать букву подряд"),
        ("arrow.left.and.right", "По пробелу", "русский или английский"),
        ("hand.tap", "Удержать е, ь или верхний ряд", "ё, ъ и цифры 1–0"),
        ("gearshape", "Удержать 123", "настройки; если строка с пробелом скрыта, они на экране символов"),
    ]

    var body: some View {
        NavigationStack {
            List {
                Section("Попробовать здесь") {
                    TryField().frame(height: 90)
                }
                Section("Включить на всём iPhone") {
                    Text("Настройки → Основные → Клавиатура → Клавиатуры → Новые клавиатуры → Refleksy")
                    Text("В любом поле нажми на глобус и выбери «Refleksy».")
                    Text("Полный доступ нужен только кнопкам «Копировать», «Вырезать» и «Вставить». Refleksy ничего не отправляет в интернет.")
                    Button("Открыть настройки") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                Section("Свой шрифт") {
                    Button("Выбрать файл шрифта") { isChoosingFont = true }
                    Text(fontNote).foregroundStyle(.secondary)
                }
                Section("Свайпы") {
                    ForEach(gestures, id: \.1) { gesture in
                        Label {
                            VStack(alignment: .leading) {
                                Text(gesture.1).bold()
                                Text(gesture.2).foregroundStyle(.secondary)
                            }
                        } icon: { Image(systemName: gesture.0) }
                    }
                }
            }
            .navigationTitle("Refleksy")
            .fileImporter(isPresented: $isChoosingFont, allowedContentTypes: [.font]) { result in
                if case .success(let url) = result { copyFont(url) }
            }
        }
    }

    private func copyFont(_ url: URL) {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            fontNote = "Не удалось прочитать файл."
            return
        }
        UIPasteboard.general.setData(data, forPasteboardType: FontStore.clipboardType)
        fontNote = "Шрифт в буфере. Теперь на клавиатуре: настройки, «Темы, шрифты и цвета», «+ Из буфера»."
    }
}
