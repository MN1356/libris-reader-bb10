import bb.cascades 1.3

Sheet {
    id: importSheet

    ImportPage {
        id: importPage
        onCloseRequested: {
            importSheet.close();
        }
    }
}
