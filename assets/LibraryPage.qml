import bb.cascades 1.3
import bb.cascades.pickers 1.0
import bb.system 1.2
import "settings"

Page {
    id: libraryPage

    actionBarVisibility: ChromeVisibility.Visible
    property bool hasCustomShelves: false

    function refreshCustomShelvesBar() {
        customShelvesChipModel.clear();
        var shelves = bookManager.customShelves;
        if (!shelves || shelves.length === 0) {
            hasCustomShelves = false;
            return;
        }
        hasCustomShelves = true;
        for (var i = 0; i < shelves.length; ++i) {
            var name = shelves[i];
            customShelvesChipModel.append({
                "name": name,
                "count": bookManager.getShelfBookCount(name),
                "isActive": (bookManager.categoryFilter === ("shelf:" + name)),
                "isAdd": false
            });
        }
        customShelvesChipModel.append({
            "name": "+",
            "count": 0,
            "isActive": false,
            "isAdd": true
        });
    }

    Menu.definition: MenuDefinition {
        id: appMenu
        objectName: "appMenu"

        helpAction: HelpActionItem {
            title: qsTr("Giới Thiệu") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_info.png"
            onTriggered: {
                app.showAbout();
            }
        }

        settingsAction: SettingsActionItem {
            title: qsTr("Cài Đặt") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_settings.png"
            onTriggered: {
                app.openSettings();
            }
        }

        actions: [
            ActionItem {
                title: qsTr("Nhập sách") + Retranslate.onLanguageChanged
                imageSource: "asset:///icons/ic_import.png"
                onTriggered: {
                    app.switchToTab("import");
                }
            },
            ActionItem {
                title: qsTr("Trang chủ") + Retranslate.onLanguageChanged
                imageSource: "asset:///icons/ic_home.png"
                onTriggered: {
                    app.switchToTab("home");
                }
            },
            ActionItem {
                title: qsTr("Quét lại") + Retranslate.onLanguageChanged
                imageSource: "asset:///icons/ic_refresh.png"
                onTriggered: {
                    bookManager.scanLibrary();
                }
            },
            ActionItem {
                title: qsTr("Thoát") + Retranslate.onLanguageChanged
                imageSource: "asset:///icons/ic_exit.png"
                onTriggered: {
                    app.promptExit();
                }
            }
        ]
    }

    actions: [
        ActionItem {
            title: qsTr("Bộ lọc") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_filter.png"
            ActionBar.placement: ActionBarPlacement.OnBar
            onTriggered: {
                filterSortSheet.open();
            }
        },
        ActionItem {
            title: bookManager.libraryViewMode === "mosaic" ?
                   (qsTr("Danh sách") + Retranslate.onLanguageChanged) :
                   (qsTr("Dạng lưới") + Retranslate.onLanguageChanged)
            imageSource: bookManager.libraryViewMode === "mosaic" ? "asset:///icons/ic_list.png" : "asset:///icons/ic_grid.png"
            ActionBar.placement: ActionBarPlacement.OnBar
            shortcuts: [
                Shortcut {
                    key: "V"
                    enabled: !libraryPage.isSearching && !searchInputField.focused
                }
            ]
            onTriggered: {
                bookManager.toggleLibraryViewMode();
            }
        },
        ActionItem {
            title: qsTr("Quản lý Kệ sách") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_shelf_manage.png"
            ActionBar.placement: ActionBarPlacement.OnBar
            onTriggered: {
                shelfManagerSheet.openForManage();
            }
        },
        ActionItem {
            title: qsTr("Mở Tệp") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_open_file.png"
            ActionBar.placement: ActionBarPlacement.InOverflow
            shortcuts: [
                Shortcut {
                    key: "O"
                    enabled: !libraryPage.isSearching && !searchInputField.focused
                }
            ]
            onTriggered: {
                app.openFilePicker();
            }
        },
        ActionItem {
            title: qsTr("Kho sách OPDS") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_opds.png"
            ActionBar.placement: ActionBarPlacement.InOverflow
            shortcuts: [
                Shortcut {
                    key: "K"
                    enabled: !libraryPage.isSearching && !searchInputField.focused
                }
            ]
            onTriggered: {
                app.openOpds();
            }
        },
        ActionItem {
            title: qsTr("Truyền sách Wi-Fi") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_wifi.png"
            ActionBar.placement: ActionBarPlacement.InOverflow
            shortcuts: [
                Shortcut {
                    key: "W"
                    enabled: !libraryPage.isSearching && !searchInputField.focused
                }
            ]
            onTriggered: {
                app.openWifiDrop();
            }
        },
        ActionItem {
            title: qsTr("Chọn nhiều") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_done.png"
            ActionBar.placement: ActionBarPlacement.InOverflow
            enabled: bookManager.bookCount > 0
            onTriggered: {
                libraryPage.startMultiSelect();
            }
        },
        ActionItem {
            title: qsTr("Quét lại") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_refresh.png"
            ActionBar.placement: ActionBarPlacement.InOverflow
            onTriggered: {
                bookManager.scanLibrary();
                libraryPage.showToast(qsTr("Đang nạp và quét thư viện sách...") + Retranslate.onLanguageChanged);
            }
        }
    ]

    property bool isSearching: false

    onIsSearchingChanged: {
        if (isSearching) {
            searchInputField.requestFocus();
        }
    }

    function openBookWithLoading(filePath) {
        if (!filePath) return;
        app.openBook(filePath);
    }

    function showToast(msg) {
        if (!msg) return;
        libraryToast.body = msg;
        libraryToast.show();
    }

    function showBookDetail(item) {
        if (!item) return;
        bookDetailSheet.openWithBook(item);
    }

    property string pendingDeletePath: ""
    property string pendingDeleteTitle: ""
    property variant pendingBatchDeletePaths: []
    property bool allSelected: false

    function activeBookListView() {
        return bookManager.libraryViewMode === "mosaic" ? mosaicListView : detailedListView;
    }

    function startMultiSelect() {
        var lv = activeBookListView();
        if (!lv || bookManager.bookCount <= 0) return;
        lv.clearSelection();
        lv.multiSelectHandler.active = true;
        updateMultiSelectStatus(lv);
    }

    function exitMultiSelect(lv) {
        if (!lv) lv = activeBookListView();
        if (!lv) return;
        lv.clearSelection();
        lv.multiSelectHandler.active = false;
        allSelected = false;
    }

    function selectedBooksFor(lv) {
        var out = [];
        if (!lv || !lv.dataModel) return out;
        var sel = lv.selectionList();
        if (!sel) return out;
        var grouped = (bookManager.groupBy !== "none");
        for (var i = 0; i < sel.length; ++i) {
            var idx = sel[i];
            if (grouped && idx.length < 2) continue;
            var item = lv.dataModel.data(idx);
            if (!item) continue;
            var p = item.filePath ? item.filePath : item.path;
            if (p) {
                out.push({ path: p, item: item });
            }
        }
        return out;
    }

    function updateMultiSelectStatus(lv) {
        if (!lv) return;
        var entries = selectedBooksFor(lv);
        var count = entries.length;
        var total = bookManager.bookCount;
        allSelected = (total > 0 && count >= total);
        if (count === 0) {
            lv.multiSelectHandler.status = qsTr("Chưa chọn sách") + Retranslate.onLanguageChanged;
        } else {
            lv.multiSelectHandler.status = qsTr("Đã chọn %1 sách").arg(count) + Retranslate.onLanguageChanged;
        }
    }

    function toggleSelectAll(lv) {
        if (!lv) return;
        var count = selectedBooksFor(lv).length;
        if (count > 0 && count >= bookManager.bookCount) {
            lv.clearSelection();
        } else {
            lv.selectAll();
        }
        updateMultiSelectStatus(lv);
    }

    function runBatchAction(lv, op) {
        var entries = selectedBooksFor(lv);
        if (entries.length === 0) {
            showToast(qsTr("Chưa chọn sách nào.") + Retranslate.onLanguageChanged);
            return;
        }
        var paths = [];
        for (var i = 0; i < entries.length; ++i) {
            paths.push(entries[i].path);
        }

        if (op === "shelf") {
            shelfManagerSheet.openForBooks(paths);
            return;
        }
        if (op === "favorite") {
            var allFav = true;
            for (var j = 0; j < entries.length; ++j) {
                if (!entries[j].item.isFavorite) { allFav = false; break; }
            }
            var nextFav = !allFav;
            var favCnt = bookManager.batchSetFavorite(paths, nextFav);
            showToast((nextFav ? qsTr("Đã thêm %1 sách vào yêu thích") : qsTr("Đã bỏ %1 sách khỏi yêu thích")).arg(favCnt) + Retranslate.onLanguageChanged);
            exitMultiSelect(lv);
            return;
        }
        if (op === "readingList") {
            var allRl = true;
            for (var k = 0; k < entries.length; ++k) {
                if (!entries[k].item.isReadingList) { allRl = false; break; }
            }
            var nextRl = !allRl;
            var rlCnt = bookManager.batchSetReadingList(paths, nextRl);
            showToast((nextRl ? qsTr("Đã thêm %1 sách vào DS đọc") : qsTr("Đã bỏ %1 sách khỏi DS đọc")).arg(rlCnt) + Retranslate.onLanguageChanged);
            exitMultiSelect(lv);
            return;
        }
        if (op === "completed") {
            var allDone = true;
            for (var m = 0; m < entries.length; ++m) {
                if (!(entries[m].item.progress >= 100)) { allDone = false; break; }
            }
            var nextDone = !allDone;
            var doneCnt = bookManager.batchSetCompleted(paths, nextDone);
            showToast((nextDone ? qsTr("Đã đánh dấu xong %1 sách") : qsTr("Đã đánh dấu chưa đọc %1 sách")).arg(doneCnt) + Retranslate.onLanguageChanged);
            exitMultiSelect(lv);
            return;
        }
        if (op === "remove") {
            var remCnt = bookManager.batchRemoveFromLibrary(paths);
            showToast(qsTr("Đã xóa %1 sách khỏi thư viện").arg(remCnt) + Retranslate.onLanguageChanged);
            exitMultiSelect(lv);
            return;
        }
        if (op === "delete") {
            pendingBatchDeletePaths = paths;
            batchDeleteDialog.body = qsTr("%1 tệp sách đã chọn sẽ bị xóa vĩnh viễn khỏi bộ nhớ máy. Bạn có chắc chắn?").arg(paths.length) + Retranslate.onLanguageChanged;
            batchDeleteDialog.show();
        }
    }

    function openShelfAssign(filePath, title) {
        shelfManagerSheet.openForBook(filePath, title);
    }

    function confirmDeleteFile(filePath, title) {
        if (!filePath) return;
        pendingDeletePath = filePath;
        pendingDeleteTitle = title ? title : filePath;
        deleteFileDialog.body = qsTr("Tệp \"%1\" sẽ bị xóa vĩnh viễn khỏi bộ nhớ máy. Bạn có chắc chắn?").replace("%1", pendingDeleteTitle) + Retranslate.onLanguageChanged;
        deleteFileDialog.show();
    }

    titleBar: TitleBar {
        kind: TitleBarKind.FreeForm
        appearance: TitleBarAppearance.Plain
        kindProperties: FreeFormTitleBarKindProperties {
            expandableArea {
                indicatorVisibility: TitleBarExpandableAreaIndicatorVisibility.Hidden
            }
            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                leftPadding: bookManager.dp(16)
                rightPadding: bookManager.dp(8)
                background: Color.create(bookManager.uiCard)
                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                Label {
                    verticalAlignment: VerticalAlignment.Center
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                    text: qsTr("Tủ Sách") + Retranslate.onLanguageChanged
                    textStyle.base: SystemDefaults.TextStyles.TitleText
                    textStyle.fontWeight: FontWeight.W500
                    textStyle.color: Color.create(bookManager.uiInk)
                    autoSize.maxLineCount: 1
                }

                Container {
                    verticalAlignment: VerticalAlignment.Center
                    preferredWidth: bookManager.dp(56)
                    preferredHeight: bookManager.dp(54)
                    focusPolicy: FocusPolicy.Touch
                    layout: DockLayout {}
                    gestureHandlers: [
                        TapHandler {
                            onTapped: {
                                libraryPage.isSearching = !libraryPage.isSearching;
                                if (!libraryPage.isSearching) {
                                    searchInputField.text = "";
                                    bookManager.setSearchQuery("");
                                }
                            }
                        }
                    ]
                    ImageView {
                        accessibility.name: (libraryPage.isSearching ? qsTr("Đóng") : qsTr("Tìm")) + Retranslate.onLanguageChanged
                        horizontalAlignment: HorizontalAlignment.Center
                        verticalAlignment: VerticalAlignment.Center
                        preferredWidth: bookManager.dp(34)
                        preferredHeight: bookManager.dp(34)
                        scalingMethod: ScalingMethod.AspectFit
                        imageSource: libraryPage.isSearching
                                     ? (bookManager.appTheme === "dark" ? "asset:///icons/ic_clear.png" : "asset:///icons/ic_clear_dark.png")
                                     : (bookManager.appTheme === "dark" ? "asset:///icons/ic_search.png" : "asset:///icons/ic_search_dark.png")
                    }
                }
            }
        }
    }

    Container {
        id: rootContainer
        layout: DockLayout {}
        background: Color.create(bookManager.uiBg)

        Container {
            horizontalAlignment: HorizontalAlignment.Fill
            verticalAlignment: VerticalAlignment.Fill
            layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                preferredHeight: 1
                background: Color.create(bookManager.uiHairline)
            }

            // 1. INLINE LIBRARY SEARCH BAR
            Container {
                id: searchBarContainer
                visible: libraryPage.isSearching
                horizontalAlignment: HorizontalAlignment.Fill
                background: Color.create(bookManager.uiCard)
                topPadding: bookManager.dp(10)
                bottomPadding: bookManager.dp(10)
                leftPadding: bookManager.dp(14)
                rightPadding: bookManager.dp(14)
                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                ImageView {
                    verticalAlignment: VerticalAlignment.Center
                    preferredWidth: bookManager.dp(24)
                    preferredHeight: bookManager.dp(24)
                    imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_search.png" : "asset:///icons/ic_search_dark.png"
                }

                TextField {
                    id: searchInputField
                    leftMargin: bookManager.dp(10)
                    verticalAlignment: VerticalAlignment.Center
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                    hintText: qsTr("Tìm theo tên sách hoặc tác giả...") + Retranslate.onLanguageChanged
                    input.submitKey: SubmitKey.Search
                    clearButtonVisible: true
                    text: bookManager.searchQuery
                    onTextChanging: {
                        bookManager.setSearchQuery(text);
                    }
                    input.onSubmitted: {
                        searchInputField.loseFocus();
                    }
                }
            }

            Container {
                visible: libraryPage.isSearching
                horizontalAlignment: HorizontalAlignment.Fill
                preferredHeight: 1
                background: Color.create(bookManager.uiHairline)
            }

            // 2. CATEGORY FILTER BAR + COMPACT STATUS STRIP
            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                background: Color.create(bookManager.uiCard)
                topPadding: bookManager.dp(10)
                bottomPadding: bookManager.dp(10)
                leftPadding: bookManager.dp(14)
                rightPadding: bookManager.dp(14)
                layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                SegmentedControl {
                    id: shelfCategoryControl
                    property bool syncingFilter: false
                    horizontalAlignment: HorizontalAlignment.Fill

                    function syncFromManager() {
                        syncingFilter = true;
                        var cf = bookManager.categoryFilter;
                        if (cf === "reading") selectedIndex = 1;
                        else if (cf === "favorites") selectedIndex = 2;
                        else if (cf === "all_scanned") selectedIndex = 3;
                        else selectedIndex = 0;
                        syncingFilter = false;
                    }

                    onCreationCompleted: {
                        syncFromManager();
                        bookManager.categoryFilterChanged.connect(syncFromManager);
                    }

                    Option {
                        text: qsTr("Tủ sách") + Retranslate.onLanguageChanged
                        value: "all"
                        selected: true
                    }
                    Option {
                        text: qsTr("Đang đọc") + Retranslate.onLanguageChanged
                        value: "reading"
                    }
                    Option {
                        text: qsTr("Yêu Thích") + Retranslate.onLanguageChanged
                        value: "favorites"
                    }
                    Option {
                        text: qsTr("Kho máy") + Retranslate.onLanguageChanged
                        value: "all_scanned"
                    }

                    onSelectedValueChanged: {
                        if (!syncingFilter && selectedValue && selectedValue !== bookManager.categoryFilter) {
                            bookManager.setCategoryFilter(selectedValue);
                        }
                    }
                }

                // Horizontal Custom Shelves Strip
                Container {
                    id: customShelvesBar
                    visible: libraryPage.hasCustomShelves
                    horizontalAlignment: HorizontalAlignment.Fill
                    topMargin: bookManager.dp(10)

                    ListView {
                        id: customShelvesListView
                        horizontalAlignment: HorizontalAlignment.Fill
                        preferredHeight: bookManager.dp(58)
                        layout: StackListLayout {
                            orientation: LayoutOrientation.LeftToRight
                        }
                        dataModel: customShelvesChipModel

                        listItemComponents: [
                            ListItemComponent {
                                type: ""
                                Container {
                                    rightPadding: bookManager.dp(10)
                                    verticalAlignment: VerticalAlignment.Center

                                    Container {
                                        background: Color.create(ListItemData.isActive ? bookManager.uiAccent : bookManager.uiHairline)
                                        topPadding: 1; bottomPadding: 1; leftPadding: 1; rightPadding: 1

                                        Container {
                                            minHeight: bookManager.dp(50)
                                            minWidth: ListItemData.isAdd ? bookManager.dp(52) : 0
                                            background: Color.create(ListItemData.isActive ? bookManager.uiActive : bookManager.uiSurface)
                                            topPadding: bookManager.dp(10)
                                            bottomPadding: bookManager.dp(10)
                                            leftPadding: bookManager.dp(18)
                                            rightPadding: bookManager.dp(18)
                                            layout: DockLayout {}

                                            Label {
                                                horizontalAlignment: HorizontalAlignment.Center
                                                verticalAlignment: VerticalAlignment.Center
                                                text: ListItemData.isAdd ? "+" : (ListItemData.name + " (" + ListItemData.count + ")")
                                                textStyle.base: ListItemData.isAdd ? SystemDefaults.TextStyles.TitleText : SystemDefaults.TextStyles.BodyText
                                                textStyle.fontWeight: ListItemData.isActive || ListItemData.isAdd ? FontWeight.Bold : FontWeight.W500
                                                textStyle.color: Color.create(ListItemData.isActive || ListItemData.isAdd ? bookManager.uiAccent : bookManager.uiInk)
                                            }
                                        }
                                    }
                                }
                            }
                        ]

                        onTriggered: {
                            var item = dataModel.data(indexPath);
                            if (!item) return;
                            if (item.isAdd) {
                                shelfManagerSheet.openForManage();
                            } else {
                                var target = "shelf:" + item.name;
                                bookManager.setCategoryFilter(bookManager.categoryFilter === target ? "all" : target);
                            }
                        }
                    }
                }

                Container {
                    topMargin: bookManager.dp(8)
                    horizontalAlignment: HorizontalAlignment.Fill
                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                    Label {
                        verticalAlignment: VerticalAlignment.Center
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        text: {
                            if (bookManager.searchQuery !== "") {
                                return (qsTr("Kết quả") + ": " + bookManager.bookCount) + Retranslate.onLanguageChanged;
                            }
                            var cf = bookManager.categoryFilter;
                            var cfLabel = "";
                            if (cf.indexOf("shelf:") === 0) cfLabel = " • " + qsTr("Kệ") + ": " + cf.substring(6);
                            else if (cf === "completed") cfLabel = " • " + qsTr("Hoàn thành");
                            else if (cf === "readingList") cfLabel = " • " + qsTr("DS đọc");
                            else if (cf === "unread") cfLabel = " • " + qsTr("Chưa đọc");
                            var unit = bookManager.language === "en" ? (bookManager.bookCount === 1 ? "book" : "books") : qsTr("cuốn");
                            return (bookManager.bookCount + " " + unit + cfLabel +
                                (bookManager.formatFilter !== "all" ? (" • " + bookManager.formatFilter.toUpperCase()) : "") +
                                (bookManager.groupBy === "author" ? (qsTr(" • Theo Tác giả") + Retranslate.onLanguageChanged) :
                                 bookManager.groupBy === "series" ? (qsTr(" • Theo Series") + Retranslate.onLanguageChanged) : "")) + Retranslate.onLanguageChanged;
                        }
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.fontWeight: FontWeight.Bold
                        textStyle.color: Color.create(bookManager.uiMuted)
                        autoSize.maxLineCount: 1
                    }

                    Container {
                        visible: (bookManager.categoryFilter !== "all" && bookManager.categoryFilter !== "") || bookManager.formatFilter !== "all" || bookManager.searchQuery !== ""
                        leftMargin: bookManager.dp(10)
                        verticalAlignment: VerticalAlignment.Center
                        background: Color.create(bookManager.uiSurface)
                        leftPadding: bookManager.dp(10)
                        rightPadding: bookManager.dp(10)
                        topPadding: bookManager.dp(4)
                        bottomPadding: bookManager.dp(4)

                        gestureHandlers: [
                            TapHandler {
                                onTapped: {
                                    bookManager.resetFilters();
                                    searchInputField.text = "";
                                }
                            }
                        ]

                        Label {
                            text: qsTr("Đặt lại") + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.SmallText
                            textStyle.fontWeight: FontWeight.Bold
                            textStyle.color: Color.create(bookManager.uiAccent)
                        }
                    }
                }
            }

            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                preferredHeight: 1
                background: Color.create(bookManager.uiHairline)
            }

            // 3. BOOKSHELF MAIN AREA
            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                layout: DockLayout {}

                // Empty State 1: Tủ sách trống
                Container {
                    visible: bookManager.bookCount === 0 && (bookManager.categoryFilter === "all" || bookManager.categoryFilter === "") && bookManager.formatFilter === "all" && bookManager.searchQuery === ""
                    horizontalAlignment: HorizontalAlignment.Center
                    verticalAlignment: VerticalAlignment.Center
                    leftPadding: bookManager.dp(28)
                    rightPadding: bookManager.dp(28)
                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                    ImageView {
                        horizontalAlignment: HorizontalAlignment.Center
                        preferredWidth: bookManager.dp(76)
                        preferredHeight: bookManager.dp(76)
                        opacity: 0.38
                        imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_book.png" : "asset:///icons/ic_book_dark.png"
                        scalingMethod: ScalingMethod.AspectFit
                    }

                    Label {
                        topMargin: bookManager.dp(14)
                        text: qsTr("Tủ sách đang trống") + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.TitleText
                        textStyle.fontWeight: FontWeight.Bold
                        textStyle.textAlign: TextAlign.Center
                        textStyle.color: Color.create(bookManager.uiInk)
                        horizontalAlignment: HorizontalAlignment.Center
                        multiline: true
                    }

                    Label {
                        topMargin: bookManager.dp(6)
                        text: qsTr("Tủ sách của bạn đang trống. Hãy mở tệp hoặc duyệt thư mục để bắt đầu đọc sách!") + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.textAlign: TextAlign.Center
                        textStyle.color: Color.create(bookManager.uiMuted)
                        multiline: true
                        horizontalAlignment: HorizontalAlignment.Center
                    }
                }

                // Empty State 2: Không khớp bộ lọc
                Container {
                    visible: bookManager.bookCount === 0 && !((bookManager.categoryFilter === "all" || bookManager.categoryFilter === "") && bookManager.formatFilter === "all" && bookManager.searchQuery === "")
                    horizontalAlignment: HorizontalAlignment.Center
                    verticalAlignment: VerticalAlignment.Center
                    leftPadding: bookManager.dp(28)
                    rightPadding: bookManager.dp(28)
                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                    ImageView {
                        horizontalAlignment: HorizontalAlignment.Center
                        preferredWidth: bookManager.dp(76)
                        preferredHeight: bookManager.dp(76)
                        opacity: 0.35
                        imageSource: bookManager.categoryFilter === "favorites" ?
                                     (bookManager.appTheme === "dark" ? "asset:///icons/ic_star.png" : "asset:///icons/ic_star_dark.png") :
                                     (bookManager.appTheme === "dark" ? "asset:///icons/ic_book.png" : "asset:///icons/ic_book_dark.png")
                        scalingMethod: ScalingMethod.AspectFit
                    }

                    Label {
                        topMargin: bookManager.dp(14)
                        text: bookManager.categoryFilter === "favorites" ?
                              (qsTr("Chưa có sách yêu thích") + Retranslate.onLanguageChanged) :
                              (qsTr("Không tìm thấy sách phù hợp") + Retranslate.onLanguageChanged)
                        textStyle.base: SystemDefaults.TextStyles.TitleText
                        textStyle.fontWeight: FontWeight.Bold
                        textStyle.textAlign: TextAlign.Center
                        textStyle.color: Color.create(bookManager.uiInk)
                        horizontalAlignment: HorizontalAlignment.Center
                        multiline: true
                    }

                    Label {
                        topMargin: bookManager.dp(6)
                        visible: bookManager.categoryFilter === "favorites"
                        text: qsTr("Hãy bấm vào biểu tượng ngôi sao để thêm sách vào mục Yêu Thích.") + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.textAlign: TextAlign.Center
                        textStyle.color: Color.create(bookManager.uiMuted)
                        multiline: true
                        horizontalAlignment: HorizontalAlignment.Center
                    }

                    Button {
                        topMargin: bookManager.dp(16)
                        appearance: ControlAppearance.Primary
                        text: qsTr("Đặt lại bộ lọc & tìm kiếm") + Retranslate.onLanguageChanged
                        horizontalAlignment: HorizontalAlignment.Center
                        onClicked: {
                            bookManager.resetFilters();
                            searchInputField.text = "";
                        }
                    }
                }

                // MOSAIC GRID VIEW
                ListView {
                    id: mosaicListView
                    function fwd_openBookWithLoading() { return libraryPage.openBookWithLoading.apply(libraryPage, arguments); }
                    function fwd_showBookDetail() { return libraryPage.showBookDetail.apply(libraryPage, arguments); }
                    function fwd_showToast() { return libraryPage.showToast.apply(libraryPage, arguments); }
                    function fwd_openShelfAssign() { return libraryPage.openShelfAssign.apply(libraryPage, arguments); }
                    function fwd_confirmDeleteFile() { return libraryPage.confirmDeleteFile.apply(libraryPage, arguments); }

                    visible: bookManager.bookCount > 0 && bookManager.libraryViewMode === "mosaic"
                    horizontalAlignment: HorizontalAlignment.Fill
                    verticalAlignment: VerticalAlignment.Fill
                    dataModel: visible ? bookManager.model : null

                    multiSelectAction: MultiSelectActionItem {
                        title: qsTr("Chọn nhiều...") + Retranslate.onLanguageChanged
                    }

                    multiSelectHandler {
                        status: qsTr("Chưa chọn sách") + Retranslate.onLanguageChanged
                        actions: [
                            ActionItem {
                                title: libraryPage.allSelected ? (qsTr("Bỏ chọn tất cả") + Retranslate.onLanguageChanged) : (qsTr("Chọn tất cả") + Retranslate.onLanguageChanged)
                                imageSource: "asset:///icons/ic_done.png"
                                ActionBar.placement: ActionBarPlacement.OnBar
                                onTriggered: { libraryPage.toggleSelectAll(mosaicListView); }
                            },
                            ActionItem {
                                title: qsTr("Thêm vào kệ...") + Retranslate.onLanguageChanged
                                imageSource: "asset:///icons/ic_library.png"
                                ActionBar.placement: ActionBarPlacement.OnBar
                                onTriggered: { libraryPage.runBatchAction(mosaicListView, "shelf"); }
                            },
                            ActionItem {
                                title: qsTr("Yêu thích") + Retranslate.onLanguageChanged
                                imageSource: "asset:///icons/ic_star.png"
                                ActionBar.placement: ActionBarPlacement.OnBar
                                onTriggered: { libraryPage.runBatchAction(mosaicListView, "favorite"); }
                            },
                            ActionItem {
                                title: qsTr("DS đọc") + Retranslate.onLanguageChanged
                                imageSource: "asset:///icons/ic_book.png"
                                ActionBar.placement: ActionBarPlacement.InOverflow
                                onTriggered: { libraryPage.runBatchAction(mosaicListView, "readingList"); }
                            },
                            ActionItem {
                                title: qsTr("Đã đọc xong") + Retranslate.onLanguageChanged
                                imageSource: "asset:///icons/ic_done.png"
                                ActionBar.placement: ActionBarPlacement.InOverflow
                                onTriggered: { libraryPage.runBatchAction(mosaicListView, "completed"); }
                            },
                            ActionItem {
                                title: qsTr("Xóa khỏi thư viện") + Retranslate.onLanguageChanged
                                imageSource: "asset:///icons/ic_clear.png"
                                ActionBar.placement: ActionBarPlacement.InOverflow
                                onTriggered: { libraryPage.runBatchAction(mosaicListView, "remove"); }
                            },
                            DeleteActionItem {
                                title: qsTr("Xóa file khỏi máy") + Retranslate.onLanguageChanged
                                onTriggered: { libraryPage.runBatchAction(mosaicListView, "delete"); }
                            }
                        ]
                        onActiveChanged: { libraryPage.updateMultiSelectStatus(mosaicListView); }
                        onCanceled: {
                            mosaicListView.clearSelection();
                            libraryPage.updateMultiSelectStatus(mosaicListView);
                        }
                    }

                    onSelectionChanged: { libraryPage.updateMultiSelectStatus(mosaicListView); }

                    layout: GridListLayout {
                        columnCount: bookManager.isHiRes ? 4 : 3
                        headerMode: bookManager.groupBy !== "none" ? ListHeaderMode.Sticky : ListHeaderMode.None
                        cellAspectRatio: 0.62
                        horizontalCellSpacing: bookManager.dp(10)
                        verticalCellSpacing: bookManager.dp(12)
                    }

                    listItemComponents: [
                        ListItemComponent {
                            type: "header"
                            SectionHeader {
                                title: ListItemData ? ListItemData : ""
                            }
                        },
                        ListItemComponent {
                            type: "item"
                            CustomListItem {
                                id: ctxCell427
                                dividerVisible: false
                                highlightAppearance: HighlightAppearance.Frame

                                contextActions: [
                                    ActionSet {
                                        title: ListItemData.title ? ListItemData.title : ""
                                        subtitle: ListItemData.author ? ListItemData.author : ""

                                        ActionItem {
                                            title: qsTr("Đọc sách") + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_open.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                ctxCell427.ListItem.view.fwd_openBookWithLoading(path);
                                            }
                                        }
                                        ActionItem {
                                            title: qsTr("Thông tin sách") + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_info.png"
                                            onTriggered: { ctxCell427.ListItem.view.fwd_showBookDetail(ListItemData); }
                                        }
                                        ActionItem {
                                            title: (ListItemData.isFavorite ? qsTr("Bỏ yêu thích") : qsTr("Yêu thích")) + Retranslate.onLanguageChanged
                                            imageSource: ListItemData.isFavorite ? "asset:///icons/ic_star_filled.png" : "asset:///icons/ic_star.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                var newState = bookManager.toggleFavorite(path);
                                                ctxCell427.ListItem.view.fwd_showToast(newState ? (qsTr("Đã thêm vào yêu thích: ") + ListItemData.title) : (qsTr("Đã bỏ yêu thích: ") + ListItemData.title));
                                            }
                                        }
                                        ActionItem {
                                            title: (ListItemData.isReadingList ? qsTr("Bỏ khỏi DS đọc") : qsTr("Thêm vào danh sách đọc")) + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_book.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                var newState = bookManager.toggleReadingList(path);
                                                ctxCell427.ListItem.view.fwd_showToast(newState ? (qsTr("Đã thêm vào DS đọc: ") + ListItemData.title) : (qsTr("Đã bỏ khỏi DS đọc: ") + ListItemData.title));
                                            }
                                        }
                                        ActionItem {
                                            title: qsTr("Thêm vào kệ...") + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_library.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                ctxCell427.ListItem.view.fwd_openShelfAssign(path, ListItemData.title);
                                            }
                                        }
                                        ActionItem {
                                            title: (ListItemData.progress >= 100 ? qsTr("Đánh dấu chưa đọc") : qsTr("Đánh dấu đã đọc xong")) + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_done.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                var isCompleted = bookManager.toggleBookCompleted(path);
                                                ctxCell427.ListItem.view.fwd_showToast(isCompleted ? (qsTr("Đã đánh dấu đã đọc xong: ") + ListItemData.title) : (qsTr("Đã đánh dấu chưa đọc: ") + ListItemData.title));
                                            }
                                        }
                                        ActionItem {
                                            title: qsTr("Xóa khỏi thư viện") + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_clear.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                bookManager.removeBookFromLibrary(path);
                                                ctxCell427.ListItem.view.fwd_showToast(qsTr("Đã xóa khỏi thư viện: ") + ListItemData.title);
                                            }
                                        }
                                        DeleteActionItem {
                                            title: qsTr("Xóa file khỏi máy") + Retranslate.onLanguageChanged
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                ctxCell427.ListItem.view.fwd_confirmDeleteFile(path, ListItemData.title);
                                            }
                                        }
                                    }
                                ]

                                Container {
                                    horizontalAlignment: HorizontalAlignment.Fill
                                    verticalAlignment: VerticalAlignment.Fill
                                    topMargin: bookManager.dp(4)
                                    leftMargin: bookManager.dp(4)
                                    rightMargin: bookManager.dp(4)
                                    background: Color.create(bookManager.uiCard)
                                    layout: DockLayout {}

                                    // Real Cover
                                    ImageView {
                                        visible: ListItemData.cover !== undefined && ListItemData.cover !== ""
                                        horizontalAlignment: HorizontalAlignment.Fill
                                        verticalAlignment: VerticalAlignment.Fill
                                        imageSource: (ListItemData.cover !== undefined && ListItemData.cover !== "") ? ("file://" + ListItemData.cover) : ""
                                        scalingMethod: ScalingMethod.AspectFill
                                    }

                                    // Real Cover Top Left: Finished Badge
                                    Container {
                                        visible: (ListItemData.cover !== undefined && ListItemData.cover !== "") && ListItemData.progress >= 100
                                        horizontalAlignment: HorizontalAlignment.Left
                                        verticalAlignment: VerticalAlignment.Top
                                        topMargin: bookManager.dp(4)
                                        leftMargin: bookManager.dp(4)
                                        background: Color.create("#D4A359")
                                        leftPadding: bookManager.dp(6)
                                        rightPadding: bookManager.dp(6)
                                        topPadding: bookManager.dp(2)
                                        bottomPadding: bookManager.dp(2)

                                        Label {
                                            text: qsTr("Hoàn thành") + Retranslate.onLanguageChanged
                                            textStyle.base: SystemDefaults.TextStyles.SmallText
                                            textStyle.fontWeight: FontWeight.Bold
                                            textStyle.color: Color.create("#0D0B09")
                                        }
                                    }

                                    // Real Cover Top Right: Frosted Format Pill
                                    Container {
                                        visible: ListItemData.cover !== undefined && ListItemData.cover !== ""
                                        horizontalAlignment: HorizontalAlignment.Right
                                        verticalAlignment: VerticalAlignment.Top
                                        topMargin: bookManager.dp(4)
                                        rightMargin: bookManager.dp(4)
                                        background: Color.create("#CC141210")
                                        leftPadding: bookManager.dp(6)
                                        rightPadding: bookManager.dp(6)
                                        topPadding: bookManager.dp(2)
                                        bottomPadding: bookManager.dp(2)

                                        Label {
                                            text: ListItemData.formatBadge
                                            textStyle.base: SystemDefaults.TextStyles.SmallText
                                            textStyle.fontWeight: FontWeight.Bold
                                            textStyle.color: Color.create("#F5EFE6")
                                        }
                                    }

                                    // Real Cover Bottom: Slim Progress Scrim
                                    Container {
                                        visible: (ListItemData.cover !== undefined && ListItemData.cover !== "") && ListItemData.progress > 0
                                        horizontalAlignment: HorizontalAlignment.Fill
                                        verticalAlignment: VerticalAlignment.Bottom
                                        background: Color.create("#BF0E0C0A")
                                        leftPadding: bookManager.dp(6)
                                        rightPadding: bookManager.dp(6)
                                        topPadding: bookManager.dp(3)
                                        bottomPadding: bookManager.dp(3)
                                        layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                                        Container {
                                            verticalAlignment: VerticalAlignment.Center
                                            layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                            preferredHeight: bookManager.dp(3)
                                            background: Color.create("#40FFFFFF")
                                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                                            Container {
                                                verticalAlignment: VerticalAlignment.Fill
                                                background: Color.create("#D4A359")
                                                layoutProperties: StackLayoutProperties {
                                                    spaceQuota: Math.max(0.001, (ListItemData.progress !== undefined ? ListItemData.progress : 0))
                                                }
                                            }
                                            Container {
                                                verticalAlignment: VerticalAlignment.Fill
                                                background: Color.Transparent
                                                visible: ListItemData.progress < 100
                                                layoutProperties: StackLayoutProperties {
                                                    spaceQuota: Math.max(0.001, 100 - (ListItemData.progress !== undefined ? ListItemData.progress : 0))
                                                }
                                            }
                                        }

                                        Label {
                                            leftMargin: bookManager.dp(5)
                                            verticalAlignment: VerticalAlignment.Center
                                            text: ListItemData.progress + "%"
                                            textStyle.base: SystemDefaults.TextStyles.SmallText
                                            textStyle.fontWeight: FontWeight.Bold
                                            textStyle.color: Color.create("#F5EFE6")
                                        }
                                    }

                                    // Coverless Book Typographic Card (No duplicate progress badges)
                                    Container {
                                        visible: ListItemData.cover === undefined || ListItemData.cover === ""
                                        horizontalAlignment: HorizontalAlignment.Fill
                                        verticalAlignment: VerticalAlignment.Fill
                                        background: Color.create(bookManager.uiCard)
                                        leftPadding: bookManager.dp(10)
                                        rightPadding: bookManager.dp(10)
                                        topPadding: bookManager.dp(10)
                                        bottomPadding: bookManager.dp(10)
                                        layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                                        Container {
                                            horizontalAlignment: HorizontalAlignment.Fill
                                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                                            Container {
                                                visible: ListItemData.progress >= 100
                                                background: Color.create("#D4A359")
                                                leftPadding: bookManager.dp(6)
                                                rightPadding: bookManager.dp(6)
                                                topPadding: bookManager.dp(2)
                                                bottomPadding: bookManager.dp(2)
                                                verticalAlignment: VerticalAlignment.Center

                                                Label {
                                                    text: qsTr("Hoàn thành") + Retranslate.onLanguageChanged
                                                    textStyle.base: SystemDefaults.TextStyles.SmallText
                                                    textStyle.fontWeight: FontWeight.Bold
                                                    textStyle.color: Color.create("#0D0B09")
                                                }
                                            }

                                            Container {
                                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                            }

                                            Container {
                                                background: Color.create(bookManager.uiSurface)
                                                leftPadding: bookManager.dp(6)
                                                rightPadding: bookManager.dp(6)
                                                topPadding: bookManager.dp(2)
                                                bottomPadding: bookManager.dp(2)
                                                horizontalAlignment: HorizontalAlignment.Right

                                                Label {
                                                    text: ListItemData.formatBadge
                                                    textStyle.base: SystemDefaults.TextStyles.SmallText
                                                    textStyle.fontWeight: FontWeight.Bold
                                                    textStyle.color: Color.create(bookManager.uiInk)
                                                }
                                            }
                                        }

                                        Container {
                                            verticalAlignment: VerticalAlignment.Center
                                            horizontalAlignment: HorizontalAlignment.Fill
                                            topMargin: bookManager.dp(6)
                                            layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }

                                            Label {
                                                horizontalAlignment: HorizontalAlignment.Center
                                                text: ListItemData.title
                                                textStyle.base: SystemDefaults.TextStyles.BodyText
                                                textStyle.fontWeight: FontWeight.Normal
                                                textStyle.textAlign: TextAlign.Center
                                                textStyle.color: Color.create(bookManager.uiInk)
                                                multiline: true
                                                autoSize.maxLineCount: 3
                                            }

                                            Label {
                                                topMargin: bookManager.dp(3)
                                                horizontalAlignment: HorizontalAlignment.Center
                                                text: ListItemData.author
                                                textStyle.base: SystemDefaults.TextStyles.SmallText
                                                textStyle.textAlign: TextAlign.Center
                                                textStyle.color: Color.create(bookManager.uiMuted)
                                                multiline: true
                                                autoSize.maxLineCount: 1
                                            }
                                        }

                                        Label {
                                            horizontalAlignment: HorizontalAlignment.Center
                                            text: ListItemData.fileSize ? ListItemData.fileSize : ""
                                            textStyle.base: SystemDefaults.TextStyles.SmallText
                                            textStyle.color: Color.create(bookManager.uiMuted)
                                        }

                                        Container {
                                            visible: ListItemData.progress > 0
                                            topMargin: bookManager.dp(5)
                                            horizontalAlignment: HorizontalAlignment.Fill
                                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                                            Container {
                                                verticalAlignment: VerticalAlignment.Center
                                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                                preferredHeight: bookManager.dp(3)
                                                background: Color.create(bookManager.uiSurface)
                                                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                                                Container {
                                                    verticalAlignment: VerticalAlignment.Fill
                                                    background: Color.create("#D4A359")
                                                    layoutProperties: StackLayoutProperties {
                                                        spaceQuota: Math.max(0.001, (ListItemData.progress !== undefined ? ListItemData.progress : 0))
                                                    }
                                                }
                                                Container {
                                                    verticalAlignment: VerticalAlignment.Fill
                                                    background: Color.Transparent
                                                    visible: ListItemData.progress < 100
                                                    layoutProperties: StackLayoutProperties {
                                                        spaceQuota: Math.max(0.001, 100 - (ListItemData.progress !== undefined ? ListItemData.progress : 0))
                                                    }
                                                }
                                            }

                                            Label {
                                                leftMargin: bookManager.dp(5)
                                                verticalAlignment: VerticalAlignment.Center
                                                text: ListItemData.progress + "%"
                                                textStyle.base: SystemDefaults.TextStyles.SmallText
                                                textStyle.fontWeight: FontWeight.Bold
                                                textStyle.color: Color.create(bookManager.uiAccent)
                                            }
                                        }
                                    }

                                    // Multi-select tint + corner checkbox overlay
                                    Container {
                                        visible: ctxCell427.ListItem.selected && ctxCell427.ListItem.view.multiSelectHandler.active
                                        horizontalAlignment: HorizontalAlignment.Fill
                                        verticalAlignment: VerticalAlignment.Fill
                                        background: Color.create("#38D4A359")
                                    }

                                    Container {
                                        visible: ctxCell427.ListItem.view.multiSelectHandler.active
                                        horizontalAlignment: HorizontalAlignment.Left
                                        verticalAlignment: VerticalAlignment.Top
                                        topMargin: bookManager.dp(6)
                                        leftMargin: bookManager.dp(6)
                                        preferredWidth: bookManager.dp(28)
                                        preferredHeight: bookManager.dp(28)
                                        background: Color.create("#FFFFFF")
                                        leftPadding: 1
                                        rightPadding: 1
                                        topPadding: 1
                                        bottomPadding: 1
                                        layout: DockLayout {}

                                        Container {
                                            horizontalAlignment: HorizontalAlignment.Fill
                                            verticalAlignment: VerticalAlignment.Fill
                                            background: ctxCell427.ListItem.selected ? Color.create(bookManager.uiAccent) : Color.create("#99000000")
                                            layout: DockLayout {}

                                            Label {
                                                visible: ctxCell427.ListItem.selected
                                                horizontalAlignment: HorizontalAlignment.Center
                                                verticalAlignment: VerticalAlignment.Center
                                                text: "✓"
                                                textStyle.base: SystemDefaults.TextStyles.SmallText
                                                textStyle.fontWeight: FontWeight.Bold
                                                textStyle.color: Color.create("#000000")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    ]

                    onTriggered: {
                        if (mosaicListView.multiSelectHandler.active) return;
                        if (bookManager.groupBy !== "none" && indexPath.length < 2) return;
                        var chosenItem = dataModel.data(indexPath);
                        if (!chosenItem) return;
                        var path = chosenItem.filePath ? chosenItem.filePath : chosenItem.path;
                        if (path) {
                            openBookWithLoading(path);
                        }
                    }
                }

                // DETAILED LIST VIEW (Full-Bleed Native Rows)
                ListView {
                    id: detailedListView
                    function fwd_openBookWithLoading() { return libraryPage.openBookWithLoading.apply(libraryPage, arguments); }
                    function fwd_showBookDetail() { return libraryPage.showBookDetail.apply(libraryPage, arguments); }
                    function fwd_showToast() { return libraryPage.showToast.apply(libraryPage, arguments); }
                    function fwd_openShelfAssign() { return libraryPage.openShelfAssign.apply(libraryPage, arguments); }
                    function fwd_confirmDeleteFile() { return libraryPage.confirmDeleteFile.apply(libraryPage, arguments); }

                    visible: bookManager.bookCount > 0 && bookManager.libraryViewMode === "detailed"
                    horizontalAlignment: HorizontalAlignment.Fill
                    verticalAlignment: VerticalAlignment.Fill
                    dataModel: visible ? bookManager.model : null

                    multiSelectAction: MultiSelectActionItem {
                        title: qsTr("Chọn nhiều...") + Retranslate.onLanguageChanged
                    }

                    multiSelectHandler {
                        status: qsTr("Chưa chọn sách") + Retranslate.onLanguageChanged
                        actions: [
                            ActionItem {
                                title: libraryPage.allSelected ? (qsTr("Bỏ chọn tất cả") + Retranslate.onLanguageChanged) : (qsTr("Chọn tất cả") + Retranslate.onLanguageChanged)
                                imageSource: "asset:///icons/ic_done.png"
                                ActionBar.placement: ActionBarPlacement.OnBar
                                onTriggered: { libraryPage.toggleSelectAll(detailedListView); }
                            },
                            ActionItem {
                                title: qsTr("Thêm vào kệ...") + Retranslate.onLanguageChanged
                                imageSource: "asset:///icons/ic_library.png"
                                ActionBar.placement: ActionBarPlacement.OnBar
                                onTriggered: { libraryPage.runBatchAction(detailedListView, "shelf"); }
                            },
                            ActionItem {
                                title: qsTr("Yêu thích") + Retranslate.onLanguageChanged
                                imageSource: "asset:///icons/ic_star.png"
                                ActionBar.placement: ActionBarPlacement.OnBar
                                onTriggered: { libraryPage.runBatchAction(detailedListView, "favorite"); }
                            },
                            ActionItem {
                                title: qsTr("DS đọc") + Retranslate.onLanguageChanged
                                imageSource: "asset:///icons/ic_book.png"
                                ActionBar.placement: ActionBarPlacement.InOverflow
                                onTriggered: { libraryPage.runBatchAction(detailedListView, "readingList"); }
                            },
                            ActionItem {
                                title: qsTr("Đã đọc xong") + Retranslate.onLanguageChanged
                                imageSource: "asset:///icons/ic_done.png"
                                ActionBar.placement: ActionBarPlacement.InOverflow
                                onTriggered: { libraryPage.runBatchAction(detailedListView, "completed"); }
                            },
                            ActionItem {
                                title: qsTr("Xóa khỏi thư viện") + Retranslate.onLanguageChanged
                                imageSource: "asset:///icons/ic_clear.png"
                                ActionBar.placement: ActionBarPlacement.InOverflow
                                onTriggered: { libraryPage.runBatchAction(detailedListView, "remove"); }
                            },
                            DeleteActionItem {
                                title: qsTr("Xóa file khỏi máy") + Retranslate.onLanguageChanged
                                onTriggered: { libraryPage.runBatchAction(detailedListView, "delete"); }
                            }
                        ]
                        onActiveChanged: { libraryPage.updateMultiSelectStatus(detailedListView); }
                        onCanceled: {
                            detailedListView.clearSelection();
                            libraryPage.updateMultiSelectStatus(detailedListView);
                        }
                    }

                    onSelectionChanged: { libraryPage.updateMultiSelectStatus(detailedListView); }

                    layout: StackListLayout {
                        headerMode: bookManager.groupBy !== "none" ? ListHeaderMode.Sticky : ListHeaderMode.None
                    }

                    listItemComponents: [
                        ListItemComponent {
                            type: "header"
                            SectionHeader {
                                title: ListItemData ? ListItemData : ""
                            }
                        },
                        ListItemComponent {
                            type: "item"
                            CustomListItem {
                                id: ctxCell819
                                dividerVisible: true
                                highlightAppearance: HighlightAppearance.Frame

                                contextActions: [
                                    ActionSet {
                                        title: ListItemData.title ? ListItemData.title : ""
                                        subtitle: ListItemData.author ? ListItemData.author : ""

                                        ActionItem {
                                            title: qsTr("Đọc sách") + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_open.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                ctxCell819.ListItem.view.fwd_openBookWithLoading(path);
                                            }
                                        }
                                        ActionItem {
                                            title: qsTr("Thông tin sách") + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_info.png"
                                            onTriggered: { ctxCell819.ListItem.view.fwd_showBookDetail(ListItemData); }
                                        }
                                        ActionItem {
                                            title: (ListItemData.isFavorite ? qsTr("Bỏ yêu thích") : qsTr("Yêu thích")) + Retranslate.onLanguageChanged
                                            imageSource: ListItemData.isFavorite ? "asset:///icons/ic_star_filled.png" : "asset:///icons/ic_star.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                var newState = bookManager.toggleFavorite(path);
                                                ctxCell819.ListItem.view.fwd_showToast(newState ? (qsTr("Đã thêm vào yêu thích: ") + ListItemData.title) : (qsTr("Đã bỏ yêu thích: ") + ListItemData.title));
                                            }
                                        }
                                        ActionItem {
                                            title: (ListItemData.isReadingList ? qsTr("Bỏ khỏi DS đọc") : qsTr("Thêm vào danh sách đọc")) + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_book.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                var newState = bookManager.toggleReadingList(path);
                                                ctxCell819.ListItem.view.fwd_showToast(newState ? (qsTr("Đã thêm vào DS đọc: ") + ListItemData.title) : (qsTr("Đã bỏ khỏi DS đọc: ") + ListItemData.title));
                                            }
                                        }
                                        ActionItem {
                                            title: qsTr("Thêm vào kệ...") + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_library.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                ctxCell819.ListItem.view.fwd_openShelfAssign(path, ListItemData.title);
                                            }
                                        }
                                        ActionItem {
                                            title: (ListItemData.progress >= 100 ? qsTr("Đánh dấu chưa đọc") : qsTr("Đánh dấu đã đọc xong")) + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_done.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                var isCompleted = bookManager.toggleBookCompleted(path);
                                                ctxCell819.ListItem.view.fwd_showToast(isCompleted ? (qsTr("Đã đánh dấu đã đọc xong: ") + ListItemData.title) : (qsTr("Đã đánh dấu chưa đọc: ") + ListItemData.title));
                                            }
                                        }
                                        ActionItem {
                                            title: qsTr("Xóa khỏi thư viện") + Retranslate.onLanguageChanged
                                            imageSource: "asset:///icons/ic_clear.png"
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                bookManager.removeBookFromLibrary(path);
                                                ctxCell819.ListItem.view.fwd_showToast(qsTr("Đã xóa khỏi thư viện: ") + ListItemData.title);
                                            }
                                        }
                                        DeleteActionItem {
                                            title: qsTr("Xóa file khỏi máy") + Retranslate.onLanguageChanged
                                            onTriggered: {
                                                var path = ListItemData.filePath ? ListItemData.filePath : ListItemData.path;
                                                ctxCell819.ListItem.view.fwd_confirmDeleteFile(path, ListItemData.title);
                                            }
                                        }
                                    }
                                ]

                                Container {
                                    horizontalAlignment: HorizontalAlignment.Fill
                                    minHeight: bookManager.dp(140)
                                    background: (ctxCell819.ListItem.selected && ctxCell819.ListItem.view.multiSelectHandler.active) ?
                                                Color.create(bookManager.uiActive) : Color.Transparent
                                    topPadding: bookManager.dp(6)
                                    bottomPadding: bookManager.dp(6)
                                    leftPadding: bookManager.dp(14)
                                    rightPadding: bookManager.dp(14)
                                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                                    // Multi-select checkbox column
                                    Container {
                                        visible: ctxCell819.ListItem.view.multiSelectHandler.active
                                        verticalAlignment: VerticalAlignment.Center
                                        rightMargin: bookManager.dp(12)
                                        preferredWidth: bookManager.dp(28)
                                        preferredHeight: bookManager.dp(28)
                                        background: Color.create(bookManager.uiHairline)
                                        leftPadding: 1
                                        rightPadding: 1
                                        topPadding: 1
                                        bottomPadding: 1
                                        layout: DockLayout {}

                                        Container {
                                            horizontalAlignment: HorizontalAlignment.Fill
                                            verticalAlignment: VerticalAlignment.Fill
                                            background: ctxCell819.ListItem.selected ? Color.create(bookManager.uiAccent) : Color.create(bookManager.uiCard)
                                            layout: DockLayout {}

                                            Label {
                                                visible: ctxCell819.ListItem.selected
                                                horizontalAlignment: HorizontalAlignment.Center
                                                verticalAlignment: VerticalAlignment.Center
                                                text: "✓"
                                                textStyle.base: SystemDefaults.TextStyles.SmallText
                                                textStyle.fontWeight: FontWeight.Bold
                                                textStyle.color: Color.create("#000000")
                                            }
                                        }
                                    }

                                    // Cover Thumbnail (near-full-height)
                                    Container {
                                        preferredWidth: bookManager.dp(88)
                                        preferredHeight: bookManager.dp(128)
                                        minWidth: bookManager.dp(88)
                                        maxWidth: bookManager.dp(88)
                                        minHeight: bookManager.dp(128)
                                        maxHeight: bookManager.dp(128)
                                        verticalAlignment: VerticalAlignment.Center
                                        background: Color.create(bookManager.uiSurface)
                                        layout: DockLayout {}

                                        ImageView {
                                            visible: ListItemData.cover !== undefined && ListItemData.cover !== ""
                                            horizontalAlignment: HorizontalAlignment.Fill
                                            verticalAlignment: VerticalAlignment.Fill
                                            imageSource: (ListItemData.cover !== undefined && ListItemData.cover !== "") ? ("file://" + ListItemData.cover) : ""
                                            scalingMethod: ScalingMethod.AspectFill
                                        }

                                        Container {
                                            visible: ListItemData.cover === undefined || ListItemData.cover === ""
                                            horizontalAlignment: HorizontalAlignment.Fill
                                            verticalAlignment: VerticalAlignment.Fill
                                            background: Color.create(bookManager.uiCard)
                                            layout: DockLayout {}

                                            Label {
                                                horizontalAlignment: HorizontalAlignment.Center
                                                verticalAlignment: VerticalAlignment.Center
                                                text: ListItemData.formatBadge
                                                textStyle.base: SystemDefaults.TextStyles.SmallText
                                                textStyle.fontWeight: FontWeight.Bold
                                                textStyle.color: Color.create(bookManager.uiAccent)
                                            }
                                        }
                                    }

                                    // Details column
                                    Container {
                                        leftMargin: bookManager.dp(14)
                                        verticalAlignment: VerticalAlignment.Center
                                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }

                                        Container {
                                            horizontalAlignment: HorizontalAlignment.Fill
                                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                                            Label {
                                                verticalAlignment: VerticalAlignment.Top
                                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                                text: ListItemData.title
                                                textStyle.base: SystemDefaults.TextStyles.TitleText
                                                textStyle.fontWeight: FontWeight.W300
                                                textStyle.color: Color.create(bookManager.uiInk)
                                                multiline: true
                                                autoSize.maxLineCount: 2
                                            }

                                            Container {
                                                visible: ListItemData.progress >= 100
                                                leftMargin: bookManager.dp(8)
                                                verticalAlignment: VerticalAlignment.Top
                                                background: Color.create("#D4A359")
                                                leftPadding: bookManager.dp(8)
                                                rightPadding: bookManager.dp(8)
                                                topPadding: bookManager.dp(2)
                                                bottomPadding: bookManager.dp(2)

                                                Label {
                                                    text: qsTr("Hoàn thành") + Retranslate.onLanguageChanged
                                                    textStyle.base: SystemDefaults.TextStyles.SmallText
                                                    textStyle.fontWeight: FontWeight.Bold
                                                    textStyle.color: Color.create("#0D0B09")
                                                }
                                            }

                                            Container {
                                                leftMargin: bookManager.dp(8)
                                                verticalAlignment: VerticalAlignment.Top
                                                layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                                                Container {
                                                    horizontalAlignment: HorizontalAlignment.Right
                                                    background: Color.create(bookManager.uiSurface)
                                                    leftPadding: bookManager.dp(8)
                                                    rightPadding: bookManager.dp(8)
                                                    topPadding: bookManager.dp(2)
                                                    bottomPadding: bookManager.dp(2)

                                                    Label {
                                                        text: ListItemData.formatBadge
                                                        textStyle.base: SystemDefaults.TextStyles.SmallText
                                                        textStyle.fontWeight: FontWeight.Bold
                                                        textStyle.color: Color.create(bookManager.uiInk)
                                                    }
                                                }

                                                Label {
                                                    visible: ListItemData.fileSize !== undefined && ListItemData.fileSize !== ""
                                                    topMargin: bookManager.dp(4)
                                                    horizontalAlignment: HorizontalAlignment.Right
                                                    text: ListItemData.fileSize ? ListItemData.fileSize : ""
                                                    textStyle.base: SystemDefaults.TextStyles.SmallText
                                                    textStyle.color: Color.create(bookManager.uiMuted)
                                                }
                                            }
                                        }

                                        Label {
                                            topMargin: bookManager.dp(2)
                                            text: ListItemData.author !== "" ? ListItemData.author : (qsTr("Tác giả không rõ") + Retranslate.onLanguageChanged)
                                            textStyle.base: SystemDefaults.TextStyles.SmallText
                                            textStyle.color: Color.create(bookManager.uiMuted)
                                            multiline: true
                                            autoSize.maxLineCount: 1
                                        }

                                        Label {
                                            visible: ListItemData.series ? true : false
                                            topMargin: bookManager.dp(2)
                                            text: (ListItemData.series ? ListItemData.series : "") + (ListItemData.seriesIndex > 0 ? (" #" + ListItemData.seriesIndex) : "")
                                            textStyle.base: SystemDefaults.TextStyles.SmallText
                                            textStyle.color: Color.create(bookManager.uiAccent)
                                            autoSize.maxLineCount: 1
                                        }

                                        Container {
                                            topMargin: bookManager.dp(8)
                                            horizontalAlignment: HorizontalAlignment.Fill
                                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                                            Container {
                                                verticalAlignment: VerticalAlignment.Center
                                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                                preferredHeight: bookManager.dp(4)
                                                minHeight: bookManager.dp(4)
                                                background: Color.create(bookManager.uiSurface)
                                                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                                                Container {
                                                    visible: (ListItemData.progress !== undefined && ListItemData.progress > 0)
                                                    verticalAlignment: VerticalAlignment.Fill
                                                    background: Color.create("#D4A359")
                                                    layoutProperties: StackLayoutProperties {
                                                        spaceQuota: Math.max(0.001, (ListItemData.progress !== undefined ? ListItemData.progress : 0))
                                                    }
                                                }
                                                Container {
                                                    visible: (ListItemData.progress === undefined || ListItemData.progress < 100)
                                                    verticalAlignment: VerticalAlignment.Fill
                                                    background: Color.Transparent
                                                    layoutProperties: StackLayoutProperties {
                                                        spaceQuota: Math.max(0.001, 100 - (ListItemData.progress !== undefined ? ListItemData.progress : 0))
                                                    }
                                                }
                                            }

                                            Label {
                                                leftMargin: bookManager.dp(10)
                                                verticalAlignment: VerticalAlignment.Center
                                                text: (ListItemData.progress > 0 ? ListItemData.progress : 0) + "%"
                                                textStyle.base: SystemDefaults.TextStyles.SmallText
                                                textStyle.fontWeight: FontWeight.Bold
                                                textStyle.color: ListItemData.progress >= 100 ? Color.create(bookManager.uiAccent) : (ListItemData.progress > 0 ? Color.create(bookManager.uiInk) : Color.create(bookManager.uiMuted))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    ]

                    onTriggered: {
                        if (detailedListView.multiSelectHandler.active) return;
                        if (bookManager.groupBy !== "none" && indexPath.length < 2) return;
                        var chosenItem = dataModel.data(indexPath);
                        if (!chosenItem) return;
                        var path = chosenItem.filePath ? chosenItem.filePath : chosenItem.path;
                        if (path) {
                            openBookWithLoading(path);
                        }
                    }
                }
            }
        }

        // BOOK LOADING OVERLAY
        Container {
            id: bookLoadingOverlay
            visible: bookManager.isLoadingBook
            horizontalAlignment: HorizontalAlignment.Fill
            verticalAlignment: VerticalAlignment.Fill
            background: bookManager.appTheme === "dark" ? Color.create("#CC0E0C0A") : Color.create("#991C1916")
            touchPropagationMode: TouchPropagationMode.Full
            layout: DockLayout {}

            gestureHandlers: [
                TapHandler {
                    onTapped: {
                        bookManager.stopWatchdog();
                        bookManager.setIsLoadingBook(false);
                    }
                }
            ]

            Container {
                horizontalAlignment: HorizontalAlignment.Center
                verticalAlignment: VerticalAlignment.Center
                preferredWidth: Math.min(bookManager.screenWidth > 0 ? bookManager.screenWidth - bookManager.dp(48) : 400, bookManager.dp(360))
                background: Color.create(bookManager.uiCard)
                leftPadding: bookManager.dp(24)
                rightPadding: bookManager.dp(24)
                topPadding: bookManager.dp(24)
                bottomPadding: bookManager.dp(24)
                layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                ActivityIndicator {
                    id: bookLoadingIndicator
                    horizontalAlignment: HorizontalAlignment.Center
                    visible: bookLoadingOverlay.visible
                    running: bookLoadingOverlay.visible
                    preferredWidth: bookManager.dp(48)
                    preferredHeight: bookManager.dp(48)
                    onVisibleChanged: { if (visible) start(); else stop(); }
                    onRunningChanged: { if (running) start(); else stop(); }
                }

                Label {
                    topMargin: bookManager.dp(14)
                    horizontalAlignment: HorizontalAlignment.Center
                    text: qsTr("Đang mở sách...") + Retranslate.onLanguageChanged
                    textStyle.base: SystemDefaults.TextStyles.SubtitleText
                    textStyle.fontWeight: FontWeight.Bold
                    textStyle.textAlign: TextAlign.Center
                    textStyle.color: Color.create(bookManager.uiInk)
                }

                Label {
                    topMargin: bookManager.dp(4)
                    horizontalAlignment: HorizontalAlignment.Center
                    text: qsTr("Vui lòng chờ trong giây lát...") + Retranslate.onLanguageChanged
                    textStyle.base: SystemDefaults.TextStyles.SmallText
                    textStyle.textAlign: TextAlign.Center
                    textStyle.color: Color.create(bookManager.uiMuted)
                }

                Button {
                    topMargin: bookManager.dp(16)
                    horizontalAlignment: HorizontalAlignment.Center
                    text: qsTr("Hủy") + Retranslate.onLanguageChanged
                    onClicked: {
                        bookManager.stopWatchdog();
                        bookManager.setIsLoadingBook(false);
                    }
                }
            }
        }
    }

    attachedObjects: [
        BookDetailSheet {
            id: bookDetailSheet
            onRequestOpenBook: {
                libraryPage.openBookWithLoading(filePath);
            }
        },
        SystemToast {
            id: libraryToast
            body: ""
        },
        SystemDialog {
            id: deleteFileDialog
            title: qsTr("Xóa file khỏi máy?") + Retranslate.onLanguageChanged
            confirmButton.label: qsTr("Xóa vĩnh viễn") + Retranslate.onLanguageChanged
            cancelButton.label: qsTr("Hủy") + Retranslate.onLanguageChanged
            onFinished: {
                if (result === SystemUiResult.ConfirmButtonSelection && libraryPage.pendingDeletePath !== "") {
                    var ok = bookManager.deleteBookFile(libraryPage.pendingDeletePath);
                    libraryPage.showToast(ok ? (qsTr("Đã xóa file: ") + libraryPage.pendingDeleteTitle) : qsTr("Không thể xóa file khỏi bộ nhớ."));
                    libraryPage.pendingDeletePath = "";
                    libraryPage.pendingDeleteTitle = "";
                }
            }
        },
        SystemDialog {
            id: batchDeleteDialog
            title: qsTr("Xóa các file đã chọn?") + Retranslate.onLanguageChanged
            confirmButton.label: qsTr("Xóa vĩnh viễn") + Retranslate.onLanguageChanged
            cancelButton.label: qsTr("Hủy") + Retranslate.onLanguageChanged
            onFinished: {
                if (result === SystemUiResult.ConfirmButtonSelection && libraryPage.pendingBatchDeletePaths.length > 0) {
                    var delCnt = bookManager.batchDeleteBookFiles(libraryPage.pendingBatchDeletePaths);
                    libraryPage.showToast(delCnt > 0 ? qsTr("Đã xóa %1 file khỏi bộ nhớ.").arg(delCnt) : qsTr("Không thể xóa file khỏi bộ nhớ."));
                    libraryPage.pendingBatchDeletePaths = [];
                    libraryPage.exitMultiSelect(libraryPage.activeBookListView());
                } else if (result !== SystemUiResult.ConfirmButtonSelection) {
                    libraryPage.pendingBatchDeletePaths = [];
                }
            }
        },
        FilterSortSheet {
            id: filterSortSheet
        },
        ShelfManagerSheet {
            id: shelfManagerSheet
            onBatchCompleted: {
                libraryPage.exitMultiSelect(libraryPage.activeBookListView());
            }
        },
        ArrayDataModel {
            id: customShelvesChipModel
        }
    ]

    onCreationCompleted: {
        bookManager.setIsLoadingBook(false);
        bookManager.pageRenderTimeout.connect(function() {
            bookManager.setIsLoadingBook(false);
        });
        bookManager.libraryViewModeChanged.connect(function() {
            mosaicListView.clearSelection();
            mosaicListView.multiSelectHandler.active = false;
            detailedListView.clearSelection();
            detailedListView.multiSelectHandler.active = false;
            libraryPage.allSelected = false;
        });
        bookManager.customShelvesChanged.connect(libraryPage.refreshCustomShelvesBar);
        bookManager.categoryFilterChanged.connect(libraryPage.refreshCustomShelvesBar);
        bookManager.bookCountChanged.connect(libraryPage.refreshCustomShelvesBar);
        libraryPage.refreshCustomShelvesBar();
    }
}
