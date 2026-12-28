use super::*;

pub(super) fn items(
    panel: &Panel,
    other_panel: bool,
    item: bool,
    kept: bool,
) -> Vec<(u16, &'static str)> {
    let tab = panel.active();
    let mut menu = Vec::new();
    if item {
        menu.extend([
            (OPEN, "Open"),
            (REVEAL, "Show in Explorer"),
            (COPY, "Copy\tCtrl+C"),
            (CUT, "Cut\tCtrl+X"),
            (PASTE, "Paste\tCtrl+V"),
            (RENAME, "Rename\tF2"),
            (DELETE, "Delete\tDel"),
        ]);
        if kept {
            menu.push((PUT_BACK, "Put back on the desktop"));
        }
        menu.extend([
            (PROPERTIES, "Properties"),
            (WINDOWS_MENU, "Windows context menu…"),
        ]);
        return menu;
    }
    let folder = Path::new(&tab.folder_path);
    if tab.panel_type.eq_ignore_ascii_case("Folder") && folder.is_absolute() {
        menu.extend([
            (REVEAL, "Open folder in Explorer"),
            (PROPERTIES, "Properties"),
        ]);
        if folder.parent().is_some() {
            menu.push((UP, "Parent folder"));
        }
        let home = Path::new(&tab.default_folder_path);
        if home.is_absolute() && home != folder {
            menu.push((HOME, "Home folder"));
        }
        menu.extend([(NEW_DIRECTORY, "New folder"), (PASTE, "Paste\tCtrl+V")]);
    } else if tab.pinned() {
        menu.push((PASTE, "Paste\tCtrl+V"));
    } else if tab.panel_type.eq_ignore_ascii_case("RecycleBin") {
        menu.push((PROPERTIES, "Properties"));
    }
    menu.extend([(REFRESH, "Refresh\tF5"), (0, "")]);
    if panel.tabs.as_ref().unwrap().len() == 1 {
        menu.extend([(RENAME_TAB, "Rename panel"), (HIDE_PANEL, "Hide panel")]);
    } else {
        menu.extend([
            (RENAME_TAB, "Rename tab"),
            (HIDE_TAB, "Hide tab"),
            (CLOSE_TAB, "Close tab"),
            (DETACH_TAB, "Detach tab"),
        ]);
        if panel
            .visible_tab_indices()
            .any(|i| i < panel.active_tab_index)
        {
            menu.push((TAB_LEFT, "Move tab left"));
        }
        if panel
            .visible_tab_indices()
            .any(|i| i > panel.active_tab_index)
        {
            menu.push((TAB_RIGHT, "Move tab right"));
        }
    }
    if other_panel {
        menu.push((MERGE_TAB, "Merge into another panel"));
    }
    menu.extend([
        (ADD_TAB, "Add tab"),
        (MANAGE_TABS, "Manage tabs"),
        (0, ""),
        (PANEL_SETTINGS, "Panel settings"),
        (VIEW, "View"),
    ]);
    if tab.view_mode.eq_ignore_ascii_case("details") {
        menu.push((COLUMNS, "Details columns…"));
    }
    menu.push((GENERAL, "Settings"));
    menu
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn panel_commands_follow_source_and_selection() {
        let mut panel = Panel::folder(Path::new(r"C:\work"));
        for kind in ["Folder", "List", "RecycleBin"] {
            panel.active_mut().panel_type = kind.into();
            let menu = items(&panel, false, false, true);
            let has = |id| menu.iter().any(|entry| entry.0 == id);
            for id in [
                DELETE,
                EMPTY_PANEL,
                CUT,
                COPY,
                RENAME,
                OPEN,
                PUT_BACK,
                WINDOWS_MENU,
                CLOSE_TAB,
                HIDE_TAB,
                DETACH_TAB,
                MERGE_TAB,
            ] {
                assert!(!has(id));
            }
            for id in [HIDE_PANEL, ADD_TAB, MANAGE_TABS, PANEL_SETTINGS] {
                assert!(has(id));
            }
            assert!(menu.contains(&(RENAME_TAB, "Rename panel")));
            assert_eq!(has(REVEAL), kind == "Folder");
            assert_eq!(has(NEW_DIRECTORY), kind == "Folder");
            assert_eq!(has(PROPERTIES), kind != "List");
            assert_eq!(has(PASTE), kind != "RecycleBin");
        }
        panel
            .tabs
            .as_mut()
            .unwrap()
            .push(Tab::folder(Path::new(r"C:\other")));
        panel.active_tab_index = 1;
        let menu = items(&panel, true, false, false);
        assert!(menu.contains(&(RENAME_TAB, "Rename tab")));
        assert!(menu.iter().any(|e| e.0 == TAB_LEFT));
        assert!(!menu.iter().any(|e| e.0 == TAB_RIGHT));
        let file = items(&panel, true, true, true);
        for id in [DELETE, REVEAL, PUT_BACK, WINDOWS_MENU, PROPERTIES] {
            assert!(file.iter().any(|e| e.0 == id));
        }
    }
}
