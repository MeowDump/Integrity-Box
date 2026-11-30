> Release Date: 01/12/2026

## Spoofing & Attestation

- Added ability to lock individual Pixel device properties.

- Added support for selecting and locking custom Pixel properties.

- Added automatic security patch spoofing based on the device's current date.

- Added an option to mock Play Integrity API requests from the Play Integrity UI.

- Photos spoofing now reads its configuration only once per process. (No battery drain)

- Added the ability to reload per-app spoofing configurations.

- Improved property hooking.

- Fixed several early-exit conditions.

- Fixed issues when overriding LineageOS properties.

- Updated Pixel properties in the Prop Spoofer UI.

- Updated HMA-OOS configuration.

- Removed Integrity Box profile support.


## Keybox Management ## 

- Added support for using a locally stored certificate revocation list during installation.

- Added automatic revocation list updates when the WebUI is launched.

- Keybox Loader now automatically terminates GMS during key imports and checks key validity and expiry.

- Keybox Downloader now automatically terminates GMS during key updates and checks key validity and expiry.

- Key validity and expiry information is now displayed on the WebUI homepage.

- Added the ability to force-reset the key database from Module Settings.

- Fixed WebUI settings backup and restoration.

- Keybox installation now validates the decoded keybox before proceeding.

- Prevented unnecessary re-stamping when the same keybox is already in use.


## Backend & Compatibility

- Tricky Store is now bundled by default. You don't need to install teesim / trickystore or ohmykeymint anymore.

- Fixed compatibility issues with the bundled resetprop-rs binaries.

- Improved Zygisk injection pause and resume handling.

- Improved the AutoPilot backend, addressing battery drain and excessive heating.

- Simplified the boot script update process.

- Added support for selecting Safe Mode using volume buttons during installation.

- Changed module ID.

- Deprecated the PIF migration script.


## WebUI & Interface

- Added experimental browser-based WebUI support. Create "/sdcard/Web" and tap the Action button to launch the WebUI in your browser. KSU WebUI is no longer required for this experimental mode.

- Moved Simplicity Mode and Hide Tile Description into the Interface section.

- Merged Photos spoofing and AutoPilot controls into Developer Mode.

- Deprecated standalone OhMyKeymint WebUI support.

- Deprecated Blogs & Guides.

- Deprecated Integrity Box Assistant.

- Deprecated Repair Mode.

- Introduced a revised module description for better clarity.

- Updated the Spanish translation.


## Module Management

- Online AI-based security checks used by certain banking apps are now blocked by default. KSU/APatch users may require a meta-mount module for this functionality. This feature is enabled by default.

- Conflicting modules are now automatically disabled by default. Removing them entirely is still recommended.

- Added automatic synchronization of Magisk DenyList processes and improved Google Wallet protection. 


## Additional Fixes

- Fixed certificate patch-level synchronization with device properties. 

- Fixed attestation mode handling to preserve the mode already used by the profile.

- Fixed key storage handling to ensure stored keys are only dropped when the keybox changes.

- Fixed keybox validation during installation and prevented unnecessary re-stamping of identical keyboxes.

#

Life have been a little difficult lately. If you can, **please remember me in your prayers 🤲**
- ####  [🏆 Click here to support my work](https://meowdump.github.io/)
