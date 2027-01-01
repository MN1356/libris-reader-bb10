import bb.cascades 1.3

Sheet {
    id: importSheet

    property string _pendingAction: ""

    ImportPage {
        id: importPage
        onCloseRequested: {
            importSheet.close();
        }
        onModalActionRequested: {
            importSheet._pendingAction = action;
            importSheet.close();
        }
    }

    onClosed: {
        if (_pendingAction === "") return;
        var act = _pendingAction;
        _pendingAction = "";
        if (act === "wifi") {
            app.openWifiDrop();
        } else if (act === "opds") {
            app.openOpds();
        } else if (act === "file") {
            app.openFilePicker();
        } else if (act === "shelf" || act === "browser") {
            app.switchToTab(act);
        }
    }
}
