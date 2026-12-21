import createMockApollo from 'helpers/mock_apollo_helper';
import getSessionAlert from 'ee/ai/duo_agents_platform/graphql/queries/get_session_alert.query.graphql';
import {
  OLDER_MESSAGES_ALERT_KEY,
  dismissSessionAlert,
  sessionAlertVariables,
  writeSessionAlert,
} from 'ee/ai/duo_agents_platform/utils/session_alert';

describe('session alert utils', () => {
  let client;

  const alert = { message: 'Failed to load earlier messages.', variant: 'danger', key: null };
  const readAlert = (workflowId) =>
    client.readQuery({ query: getSessionAlert, variables: sessionAlertVariables(workflowId) })
      ?.sessionAlert ?? null;

  beforeEach(() => {
    client = createMockApollo().defaultClient;
  });

  it('builds the variables from a numeric or string session ID', () => {
    expect(sessionAlertVariables(5)).toEqual({ workflowId: '5' });
    expect(sessionAlertVariables('5')).toEqual({ workflowId: '5' });
  });

  it('stores an alert per session', () => {
    writeSessionAlert(client, 1, alert);

    expect(readAlert(1)).toEqual(alert);
    expect(readAlert(2)).toBeNull();
  });

  describe('dismissSessionAlert', () => {
    it('clears the alert of the session', () => {
      writeSessionAlert(client, 1, alert);
      writeSessionAlert(client, 2, alert);

      dismissSessionAlert(client, 1);

      expect(readAlert(1)).toBeNull();
      expect(readAlert(2)).toEqual(alert);
    });

    describe('with a key', () => {
      it('clears an alert with that key', () => {
        writeSessionAlert(client, 1, { ...alert, key: OLDER_MESSAGES_ALERT_KEY });

        dismissSessionAlert(client, 1, { key: OLDER_MESSAGES_ALERT_KEY });

        expect(readAlert(1)).toBeNull();
      });

      it('keeps an alert with another key', () => {
        writeSessionAlert(client, 1, alert);

        dismissSessionAlert(client, 1, { key: OLDER_MESSAGES_ALERT_KEY });

        expect(readAlert(1)).toEqual(alert);
      });

      it('does nothing without an alert', () => {
        dismissSessionAlert(client, 1, { key: OLDER_MESSAGES_ALERT_KEY });

        expect(readAlert(1)).toBeNull();
      });
    });
  });
});
