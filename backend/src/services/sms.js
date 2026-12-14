/**
 * Sends SMS messages through the provider named by SMS_PROVIDER.
 * - console: prints the message to the server log. Config validation refuses it in production.
 * - notifylk: sends through the Notify.lk gateway (https://developer.notify.lk/api-endpoints).
 */
const env = require('../config/env');

const NOTIFYLK_SEND_URL = 'https://app.notify.lk/api/v1/send';
const REQUEST_TIMEOUT_MS = 10_000;

/** Notify.lk wants 94XXXXXXXXX; phones are stored as +94XXXXXXXXX. */
const toNotifyLkNumber = (phone) => phone.replace(/^\+/, '');

async function sendWithNotifyLk(phone, message) {
  // Sent as a form body, not in the URL, so the API key does not end up in request logs.
  const body = new URLSearchParams({
    user_id: env.NOTIFYLK_USER_ID,
    api_key: env.NOTIFYLK_API_KEY,
    sender_id: env.NOTIFYLK_SENDER_ID,
    to: toNotifyLkNumber(phone),
    message,
  });

  const response = await fetch(NOTIFYLK_SEND_URL, {
    method: 'POST',
    body,
    signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
  });
  const result = await response.json().catch(() => null);

  if (!response.ok || result?.status !== 'success') {
    const detail = result ? JSON.stringify(result) : `HTTP ${response.status}`;
    throw new Error(`Notify.lk rejected the message: ${detail}`);
  }
}

const providers = {
  async console(phone, message) {
    console.info(`[SMS to ${phone}] ${message}`);
  },
  notifylk: sendWithNotifyLk,
};

const sms = {
  async send(phone, message) {
    await providers[env.SMS_PROVIDER](phone, message);
  },
};

module.exports = sms;
