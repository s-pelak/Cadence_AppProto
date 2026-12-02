import Foundation

// MARK: - FoodPhotoEstimator
//
// The photo-estimate callback behind MealEntryView's `estimatePhoto`.
// A photo estimate is a macro guess from a picture — it can only ever
// be an estimate, and the user can always log by text instead.
//
// There is deliberately NO cloud estimator in this app: the only
// on-device route is Apple Foundation Models (see CadeProseService),
// and no on-device food-photo model ships yet. `NoPhotoEstimator`
// returns nil, and MealEntryView shows its honest "photo estimates
// aren't available yet" state. When an on-device estimator lands, it
// adopts this protocol and the view needs no change. Do not wire a
// server or an API key here.

public protocol FoodPhotoEstimator: Sendable {
    func estimatePhoto(_ data: Data) -> FuelPhotoEstimate?
}

/// The shipped estimator: none yet. Returns nil for every photo.
public struct NoPhotoEstimator: FoodPhotoEstimator {
    public init() {}
    public func estimatePhoto(_ data: Data) -> FuelPhotoEstimate? { nil }
}
