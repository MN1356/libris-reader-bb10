import bb.cascades 1.3

Sheet {
    id: aboutSheet

    property bool _openSettingsAfterClose: false

    AboutPage {
        id: aboutPage
        onCloseRequested: {
            aboutSheet.close();
        }
        onSettingsRequested: {
            aboutSheet._openSettingsAfterClose = true;
            aboutSheet.close();
        }
    }

    onClosed: {
        if (_openSettingsAfterClose) {
            _openSettingsAfterClose = false;
            app.openSettings();
        }
    }
}
