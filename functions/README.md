# Live service notification function

`notifyLiveServiceStartedFirestore` watches `live_service/status` and sends one FCM notification to the `live_service` topic when `isLive` rises to true. It uses Firebase Admin credentials provided by the Cloud Functions runtime; the React dashboard never contains FCM credentials.

`sendQueuedNotification` watches new `notifications/{id}` records. It validates `title`, `message`, and the allowed topic, sends the record through FCM, and updates its status to `sent` or `failed`.

The function uses Node.js 22 because Node.js 20 is no longer available for new deployments.

Deploy from this Flutter project root:

```bash
firebase deploy --only functions:notifyLiveServiceStarted
```
