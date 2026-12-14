const env = require('../src/config/env');
const sms = require('../src/services/sms');

const jsonResponse = (status, body) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

describe('Notify.lk SMS provider', () => {
  const original = { ...env };
  let fetchMock;

  beforeEach(() => {
    Object.assign(env, {
      SMS_PROVIDER: 'notifylk',
      NOTIFYLK_USER_ID: 'user-1',
      NOTIFYLK_API_KEY: 'key-1',
      NOTIFYLK_SENDER_ID: 'NotifyDEMO',
    });
    fetchMock = jest.spyOn(global, 'fetch');
  });

  afterEach(() => {
    Object.assign(env, original);
    fetchMock.mockRestore();
  });

  test('posts the message with the number in 94XXXXXXXXX form', async () => {
    fetchMock.mockResolvedValue(jsonResponse(200, { status: 'success', data: 'Sent' }));

    await sms.send('+94771234567', 'Your code is 123456');

    expect(fetchMock).toHaveBeenCalledTimes(1);
    const [url, options] = fetchMock.mock.calls[0];
    expect(url).toBe('https://app.notify.lk/api/v1/send');
    expect(options.method).toBe('POST');
    expect(Object.fromEntries(options.body)).toEqual({
      user_id: 'user-1',
      api_key: 'key-1',
      sender_id: 'NotifyDEMO',
      to: '94771234567',
      message: 'Your code is 123456',
    });
  });

  test('throws when Notify.lk does not report success', async () => {
    fetchMock.mockResolvedValue(jsonResponse(200, { status: 'error', message: 'Low balance' }));

    await expect(sms.send('+94771234567', 'hi')).rejects.toThrow('Low balance');
  });

  test('throws on an HTTP error without a JSON body', async () => {
    fetchMock.mockResolvedValue(new Response('Bad gateway', { status: 502 }));

    await expect(sms.send('+94771234567', 'hi')).rejects.toThrow('HTTP 502');
  });
});

describe('console SMS provider', () => {
  test('prints the message and makes no request', async () => {
    const fetchMock = jest.spyOn(global, 'fetch');
    const log = jest.spyOn(console, 'info').mockImplementation(() => {});

    await sms.send('+94771234567', 'hello');

    expect(log).toHaveBeenCalledWith('[SMS to +94771234567] hello');
    expect(fetchMock).not.toHaveBeenCalled();
    fetchMock.mockRestore();
    log.mockRestore();
  });
});
