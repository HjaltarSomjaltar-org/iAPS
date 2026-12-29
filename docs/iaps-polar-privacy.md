# iAPS Boost – Polar Instrument: Privacy Policy

Effective: December 29, 2026  
Applies to: iAPS Boost Polar private beta, version 1.0.1, for Garmin Fenix 7.

## Scope and purpose

This policy covers the Polar Garmin watch face, not the separate iAPS phone app, CGM, insulin pump, Garmin Connect, or any other service. The watch face is a read-only secondary display for personal testing.

## Data used by the watch face

The watch face receives the following information from the compatible iAPS phone app through Garmin Connect IQ phone-to-watch messaging: glucose value, trend, delta and timestamps; insulin on board, temporary basal rate and expiry, insulin sensitivity factor, loop status and timestamp, Boost status and decision text, and display units. It reads heart rate, daily step count, battery level, and the time and date from the watch for display.

This information is used to render the watch face and indicate the freshness of the information. Recent values and display preferences may be stored locally in the watch application's storage so they can be displayed between updates. The watch face sends a read-only status request to the paired phone to request refreshed data. It does not send its heart rate or step readings to the iAPS dosing algorithm and cannot command insulin delivery.

## Sharing and retention

The Polar watch face does not implement its own remote analytics, advertising, or cloud data endpoint. The implementation uses Garmin's device communications to exchange status requests and display information with the paired phone. The developer does not receive the user's glucose or insulin readings through this watch face. Garmin and the separately installed phone app may handle information under their own privacy policies and settings.

Local cached values are replaced as new records are received; stale readings may remain cached but are not presented as current. To stop the data connection, remove the watch face or disable the compatible Garmin connection in iAPS. To remove the watch face's local data, uninstall it and use the device's available app-data removal controls.

## Safety and testing

The watch face is a private beta and is not intended to replace the primary glucose monitoring system or to be used for treatment decisions.

## Contact

For questions about this watch face, contact its developer through the Connect IQ listing's developer contact option or the project repository: https://github.com/HjaltarSomjaltar-org/iAPS.
