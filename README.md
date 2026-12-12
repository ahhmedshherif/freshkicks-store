# Freshkicks Store

Flutter for Android and iOS. The shopping WebView uses Freshkicks' WooCommerce store and shares one cart/checkout session within the app. Explore uses the public WooCommerce Store API. Saved items and appearance stay on the device. There is no native account, and the app excludes the storefront's sign-in and registration routes.

## Build and release

- App name: Freshkicks Store
- Android application ID and iOS bundle ID: `com.freshkickseg.store`
- iOS minimum: 15.0
- App Store Connect ID: `6846326771`
- OneSignal App ID: `72621ec2-fcb2-4f85-acfc-fa4fbc568251`
- Storefront: [freshkicks-eg.com](https://freshkicks-eg.com/)
- Public policy: [Freshkicks Privacy Policy](https://freshkicks-eg.com/privacy-policy-2/)

The launcher uses the storefront’s black mark on white. The Google Play icon is at `assets/play-store-icon.png`. Use Flutter 3.41.4 locally. Set `ONESIGNAL_DISABLE_LOCATION=1` before building. The Codemagic release workflows set it for both platforms. Build an Android development APK with `flutter build apk --debug`.

The Codemagic workflows export signed artifacts. Configure the `freshkicks_push` group with the public `ONESIGNAL_APP_ID`, the Android upload identity as `freshkicks_upload`, and the App Store Connect integration as `freshkicks_app_store`. Use a distribution profile that includes Push Notifications for the Runner bundle ID.

In OneSignal, connect Firebase Cloud Messaging v1 for Android and Apple Push Notification service for iOS. Use credentials scoped to this app or project and store them through each service's credential interface. Push is opt-in under Settings. Leave OneSignal's Launch URL empty and use additional data `{"url":"https://freshkicks-eg.com/shop/"}` to open a storefront page. Use a test subscription on each physical platform before campaigns. The iOS target is configured for standard alerts and tap handling.

## Draft store listing

**Subtitle**
Sneakers, styles and new drops

**Description**
Shop Freshkicks for sneakers and footwear. Search the catalog, save products for later, and shop as a guest. Turn on optional store updates or two daily offer reminders in Settings. Find Freshkicks customer support and the privacy policy in Settings.

**Review notes**
Freshkicks Store sells physical footwear. Explore searches the store catalog through WooCommerce. Open a product, choose an available variant on the product page, and add it to your bag. The Bag tab opens the WooCommerce cart and checkout. Shopping takes place as a guest. Saved stores products locally on the device. Settings includes appearance, optional notifications, the privacy policy, and support. Notifications can link to the store. The separate Daily offer reminders switch is off by default. If enabled, two local notifications are scheduled for 1 PM and 8 PM Cairo time and open the storefront’s Shop Now destination. Android may delay routine reminders under system power management.

## Release verification

Capture real screens from a tested Android release and a selected TestFlight build. Exercise guest shipping and payment, payment return or cancellation, WebView network recovery, and notification denial and delivery on physical devices. Use sandbox payment when available. Verify App Store Privacy and Google Play Data safety with the actual app, hosted checkout, payment services, and production WooCommerce configuration.

| Data flow | Source and destination | Purpose and control |
| --- | --- | --- |
| Favorites, appearance, and reminder preference | Device preferences | Local shortcuts, appearance, and management of scheduled offers. Remove a favorite inside Saved. |
| Search and catalog requests | App to the Freshkicks storefront | Return matching products and current prices. Store-side request handling and retention require confirmation. |
| Cart, contact and shipping details | Shopper to WooCommerce in the WebView | Complete and fulfill guest orders. Verify merchant retention and policy disclosures. |
| Payment details | Shopper to the checkout provider selected on the storefront | Process a payment. Verify actual provider and redirect behavior before release. |
| Mobile subscription and delivery data | Device, OneSignal, FCM or APNs | Deliver optional push. The Settings switch lets the shopper opt out. Verify vendor retention and actual production declarations. |
| Hosted analytics and ads | Storefront plugins and server integrations | The WebView blocks observed tracking resources. Server-side Meta Conversions API behavior and any resulting tracking still require verification on the merchant side. |
