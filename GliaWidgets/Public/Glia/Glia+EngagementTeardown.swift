import Foundation

extension Glia {
    /// Closes every piece of UI Widgets owns and clears what the outgoing visitor left behind, so
    /// the next visitor on the device can't see or send it. Does not contact Core. Used after Core
    /// has already dropped the engagement (deauthentication, clearing the visitor session).
    ///
    /// - Parameter endedCallVisualizerEngagement: Pass `true` only when a Call Visualizer
    ///   engagement was ongoing, because ending its session reports `.ended` to the integrator.
    func clearVisitorUIAndData(endedCallVisualizerEngagement: Bool = false) {
        // TODO: MOB-5838 Nothing is cleared when the app is terminated without a logout. The next visitor
        // to log in then finds the attachments of the previous one still stored on the device.
        // TODO: MOB-5838 Remove delivered Glia notifications here once Core provides a way to do it.
        visitorSessionID = UUID()
        visitorCancelBag.removeAll()
        interactor?.cleanup()
        alertManager.reset()
        rootCoordinator?.dismissSurvey()
        closeRootCoordinator()
        callVisualizer.closeVisitorCodeDialog()
        if endedCallVisualizerEngagement {
            callVisualizer.endSession()
        }
        engagementRestorationState = .none
        environment.imageViewCache.removeAll()
        FileSystemStorage.removeAllDataInBackground(
            in: .caches(environment.fileManager),
            fileManager: environment.fileManager
        )
    }

    func closeRootCoordinator() {
        rootCoordinator?.popCoordinator()
        rootCoordinator?.end(surveyPresentation: .doNotPresentSurvey)
        rootCoordinator = nil
    }
}
