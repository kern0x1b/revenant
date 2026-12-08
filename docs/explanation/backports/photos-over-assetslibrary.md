# Photos over AssetsLibrary

`frameworks/Backports/src/Photos` maps the PhotoKit classes onto AssetsLibrary. The design is described in
`docs/reference/backports/Photos/README.md`. This page lists how each class maps, and which parts are open.

## Mapping

| Symbol | Backport file | How it maps |
| --- | --- | --- |
| `PHAsset` | `PHAsset8.m` | Over `ALAsset`. Identity is `ALAssetPropertyAssetURL`; media type and creation date are `ALAsset` properties. |
| `PHAssetCollection` | `PHCollection8.m` | Over `ALAssetsGroup` by type. The saved photos group is the user library. The Videos smart album filters by media type. |
| `PHImageManager`, `PHCachingImageManager` | `PHImageManager8.m` | Over `ALAssetRepresentation`: `aspectRatioThumbnail`, `fullScreenImage`, `fullResolutionImage`. Aspect-fill cropping is drawn natively (`revenant_image`). Prefetch uses the same request path and a 12 MiB LRU cache (`RevenantPhotosImageCache.m`). |
| `PHFetchResult`, `PHFetchOptions` | `PHFetchResult8.m`, `PHFetchOptions8.m` | Native. A snapshot of the group, with the predicate, sort and fetch limit applied. |
| `PHImageRequestOptions`, `PHVideoRequestOptions`, `PHImageRequestID`, `PHImageManagerMaximumSize` | `PHImageManager8.m` | Native request bookkeeping. `cancelImageRequest:` stops a request that has not been delivered. |
| `PHPhotoLibrary`, `PHAuthorizationStatus` | `PHPhotoLibrary.m` | Over `ALAssetsLibrary authorizationStatus`. The access-level variants return the same status. `.limited` is never produced. |
| `PHPhotoLibraryChangeObserver` | `PHPhotoLibraryChangeObserver8.m` | Observes `ALAssetsLibraryChangedNotification` and turns it into a diff. |
| `PHChange`, `changeDetails(for:)` | `PHChange8.m` | Native diff: insertions, removals, changes and moves. |
| `PHAssetResource`, `PHAssetResourceManager` | `PHAssetResource9.m`, `PHAssetResourceManager9.m` | Bytes from the default representation, read in 1 MiB chunks. `locallyAvailable` reports whether that representation exists. |
| `PHAssetCreationRequest` | `PHAssetCreationRequest9.m` | The write APIs map 1:1. `placeholderForCreatedAsset` is resolved after the write completes. |
| `PHAssetChangeRequest`, `PHAssetCollectionChangeRequest` | `PHAssetChangeRequest8.m`, `PHAssetCollectionChangeRequest8.m` | Album add maps to `ALAssetsGroup addAsset:`. Deletion, favorites and hidden state are refused with a change error. |
| `PHLivePhoto`, `PHLivePhotoRequestOptions` | `PHLivePhoto9.m`, `PHLivePhotoRequestOptions.m` | Requests are refused with `PHPhotosErrorRequestNotSupportedForAsset`. |
| `PHPickerViewController`, `PHPickerResult`, `PHPickerConfiguration`, `PHPickerFilter` | `PHPickerViewController14.m`, `PHPickerViewController16.m`, `PHPickerResult14.m`, `PHPickerConfiguration14.m`, `PHPickerFilter14.m` ... `PHPickerFilter16.m` | The iOS 14 and 16 picker classes. |

The AssetsLibrary identifier `ALAssetPropertyAssetURL` stands in for `localIdentifier`.

## Limits

- Smart albums other than the user library and Videos are not provided. A fetch for Favorites or Screenshots returns an
  empty result, not a stand-in collection (`revenant_collectionsWithType:subtype:` in `PHCollection8.m`). AssetsLibrary
  has no collection of either kind.
- `PhotosUI` is not part of `src/Photos`.
- No test in the tree checks on a device that the identifier mapping gives the same identifier across launches and
  reinstalls, which a persisted `localIdentifier` needs.
- No test in the tree checks on a device that `requestAuthorization` shows a prompt.
- Moves are host-tested by `frameworks/Backports/tests/Photos/photo_moves_test.m`. No test runs the glue against a library
  on a device.
