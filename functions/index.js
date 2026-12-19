const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const { logger } = require('firebase-functions');
const { onDocumentWritten } = require('firebase-functions/v2/firestore');

initializeApp();

const db = getFirestore();
const LIVE_TOPIC = 'live_service';
const NOTIFICATION_TOPICS = new Set(['live_service', 'ministry_updates', 'events']);
const ANDROID_CHANNELS = {
  live_service: 'as_live_service_v2',
  ministry_updates: 'as_ministry_updates_v2',
  events: 'as_events_v2',
};
const MAX_NOTIFICATION_IMAGE_BYTES = 1024 * 1024;
const SUPPORTED_NOTIFICATION_IMAGE_TYPES = new Set([
  'image/jpeg',
  'image/png',
  'image/bmp',
]);

async function validateNotificationImage(rawImageUrl) {
  const imageUrl = String(rawImageUrl || '').trim();
  if (!imageUrl) return { url: '', status: 'not_requested' };

  try {
    const parsedUrl = new URL(imageUrl);
    if (parsedUrl.protocol !== 'https:') {
      return { url: '', status: 'omitted', error: 'Image URL must use HTTPS.' };
    }

    const response = await fetch(imageUrl, {
      method: 'HEAD',
      redirect: 'follow',
      signal: AbortSignal.timeout(5000),
    });

    if (!response.ok) {
      return {
        url: '',
        status: 'omitted',
        error: `Image URL returned HTTP ${response.status}.`,
      };
    }

    const contentType = (response.headers.get('content-type') || '')
      .split(';')[0]
      .trim()
      .toLowerCase();
    const contentLength = Number(response.headers.get('content-length') || 0);

    if (!SUPPORTED_NOTIFICATION_IMAGE_TYPES.has(contentType)) {
      return {
        url: '',
        status: 'omitted',
        error: 'Image must be a JPEG, PNG, or BMP file.',
      };
    }

    if (contentLength > MAX_NOTIFICATION_IMAGE_BYTES) {
      return {
        url: '',
        status: 'omitted',
        error: 'Image is larger than the 1 MB FCM limit.',
      };
    }

    return { url: imageUrl, status: 'validated' };
  } catch (error) {
    return {
      url: '',
      status: 'omitted',
      error: `Image could not be verified: ${String(error?.message || error)}`,
    };
  }
}

function safeEventId(event) {
  const rawId = event.id || `${event.data?.after?.updateTime?.toMillis?.() || Date.now()}`;
  return String(rawId).replace(/[^a-zA-Z0-9_-]/g, '_').slice(0, 150);
}

exports.notifyLiveServiceStartedFirestore = onDocumentWritten('live_service/status', async (event) => {
  const before = event.data?.before?.data() || {};
  const after = event.data?.after?.data();

  if (!after || before.isLive === true || after.isLive !== true) return;

  const eventId = safeEventId(event);
  const deliveryRef = db.collection('live_service_notification_events').doc(eventId);
  let claimed = false;

  await db.runTransaction(async (transaction) => {
    const existing = await transaction.get(deliveryRef);
    if (existing.exists && ['sending', 'sent'].includes(existing.data()?.status)) return;
    transaction.set(deliveryRef, {
      status: 'sending',
      topic: LIVE_TOPIC,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    claimed = true;
  });

  if (!claimed) return;

  const title = String(after.title || 'Live Service Is Now On Air').trim();
  const streamUrl = String(after.streamUrl || '').trim();
  const message = {
    topic: LIVE_TOPIC,
    notification: { title, body: 'Join us now for the live service.' },
    data: { type: LIVE_TOPIC, route: LIVE_TOPIC, title, streamUrl },
    android: {
      priority: 'high',
      notification: {
        channelId: ANDROID_CHANNELS[LIVE_TOPIC],
        sound: 'default',
      },
    },
    apns: { payload: { aps: { sound: 'default' } } },
  };

  try {
    const messageId = await getMessaging().send(message);
    await deliveryRef.update({ status: 'sent', messageId, sentAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() });
    await db.collection('notifications').doc(`live_${eventId}`).set({
      id: `live_${eventId}`,
      title,
      message: 'Join us now for the live service.',
      link: streamUrl,
      topic: LIVE_TOPIC,
      source: 'live_service',
      status: 'sent',
      sentAt: FieldValue.serverTimestamp(),
      createdAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    logger.info('Live service notification sent', { eventId, messageId });
  } catch (error) {
    await deliveryRef.update({ status: 'failed', error: String(error?.message || error), updatedAt: FieldValue.serverTimestamp() });
    logger.error('Live service notification failed', { eventId, error });
    throw error;
  }
});

exports.sendQueuedNotification = onDocumentWritten('notifications/{notificationId}', async (event) => {
  const before = event.data?.before?.data() || {};
  const after = event.data?.after;
  const notification = after?.data();

  // Process a new queued record or a record explicitly moved back into queued.
  // Ignore follow-up writes while it is already queued so the send is claimed once.
  if (!after?.exists || notification?.status !== 'queued' || before.status === 'queued') return;

  const notificationRef = after.ref;
  let claimed = false;

  await db.runTransaction(async (transaction) => {
    const current = await transaction.get(notificationRef);
    if (!current.exists || current.data()?.status !== 'queued') return;
    transaction.update(notificationRef, {
      status: 'sending',
      sendingAt: FieldValue.serverTimestamp(),
    });
    claimed = true;
  });

  if (!claimed) return;

  const topic = String(notification.topic || '').trim();
  const title = String(notification.title || '').trim();
  const body = String(notification.message || '').trim();
  const link = String(notification.link || '').trim();
  const type = String(notification.type || topic).trim();
  const route = String(notification.route || type).trim();
  const announcementId = String(notification.announcementId || '').trim();
  const rawImageUrl = notification.imageUrl || notification.image_url || notification.image;
  const imageCheck = await validateNotificationImage(rawImageUrl);
  const imageUrl = imageCheck.url;

  if (!NOTIFICATION_TOPICS.has(topic) || !title || !body) {
    await notificationRef.update({
      status: 'failed',
      error: 'A valid topic, title, and message are required.',
      failedAt: FieldValue.serverTimestamp(),
    });
    return;
  }

  const message = {
    topic,
    notification: { title, body, ...(imageUrl ? { imageUrl } : {}) },
    data: {
      type,
      route,
      title,
      link,
      imageUrl,
      ...(announcementId ? { announcementId } : {}),
    },
    android: {
      priority: 'high',
      notification: {
        channelId: ANDROID_CHANNELS[topic],
        sound: 'default',
        ...(imageUrl ? { imageUrl } : {}),
      },
    },
    apns: {
      payload: { aps: { sound: 'default' } },
      ...(imageUrl ? { fcmOptions: { imageUrl } } : {}),
    },
  };

  try {
    const messageId = await getMessaging().send(message);
    await notificationRef.update({
      status: 'sent',
      messageId,
      sentAt: FieldValue.serverTimestamp(),
      error: FieldValue.delete(),
      imageStatus: imageCheck.status,
      ...(imageCheck.error
        ? { imageError: imageCheck.error }
        : { imageError: FieldValue.delete() }),
    });
    logger.info('Queued notification sent', { notificationId: after.id, topic, messageId });
  } catch (error) {
    await notificationRef.update({
      status: 'failed',
      error: String(error?.message || error),
      failedAt: FieldValue.serverTimestamp(),
    });
    logger.error('Queued notification failed', { notificationId: after.id, topic, error });
  }
});
