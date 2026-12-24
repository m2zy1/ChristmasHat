import Foundation

enum Language: String {
    case zh, en
}

/// Every key needs both translations.
enum Msg {
    case title, subtitle, switchLanguage, start, pause, paused, choose, areas, effects
    case icons, dock, menuBar, santa, snow, drift, penguin
    case background, hint, about, author, originalProject, bili, close, open, exit, tip
    case searching, desktop, permission, permissionButton, port

    func text(_ language: Language) -> String {
        let pair = table
        return language == .zh ? pair.0 : pair.1
    }

    private var table: (String, String) {
        switch self {
        case .title: ("圣诞帽", "Christmas Hat")
        case .subtitle: ("CHRISTMAS HAT", "DESKTOP DECORATIONS")
        case .switchLanguage: ("English", "简体中文")
        case .start: ("启动", "Start")
        case .pause: ("暂停", "Pause")
        case .paused: ("已暂停", "Paused")
        case .choose: ("请至少选择一个装饰区域", "Select at least one area")
        case .areas: ("装饰区域", "Decorate")
        case .effects: ("动画效果", "Effects")
        case .icons: ("桌面图标", "Desktop icons")
        case .dock: ("程序坞", "Dock")
        case .menuBar: ("菜单栏图标", "Menu bar icons")
        case .santa: ("圣诞老人发帽", "Santa delivers hats")
        case .snow: ("全局飘雪", "Snowfall")
        case .drift: ("程序坞积雪", "Dock snow")
        case .penguin: ("企鹅滑冰", "Skating penguin")
        case .background: ("关闭面板后仍在菜单栏运行", "Closing hides the panel")
        case .hint: ("右键菜单栏圣诞帽可退出", "Right-click the menu bar hat to quit")
        case .about: ("关于", "About")
        case .author: ("原作者", "Original author")
        case .originalProject: ("原项目 GitHub", "Original project")
        case .bili: ("Bilibili 主页", "Bilibili profile")
        case .close: ("关闭", "Close")
        case .open: ("打开面板", "Open panel")
        case .exit: ("退出圣诞帽", "Exit Christmas Hat")
        case .tip: ("左键打开面板，右键查看菜单", "Click to open, right-click for options")
        case .searching: ("正在查找图标…", "Finding icons…")
        case .desktop: ("桌面", "Desktop")
        case .permission: ("需要“辅助功能”权限来定位图标，授权后自动开始", "Allow Accessibility access to find icons")
        case .permissionButton: ("打开设置", "Open Settings")
        case .port: ("macOS 移植版，改动说明见 README", "macOS port. See README for changes")
        }
    }
}
