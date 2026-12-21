import getSessionAlert from '../graphql/queries/get_session_alert.query.graphql';

export const OLDER_MESSAGES_ALERT_KEY = 'older-messages';

export const sessionAlertVariables = (workflowId) => ({ workflowId: String(workflowId) });

export const writeSessionAlert = (client, workflowId, sessionAlert) => {
  client.writeQuery({
    query: getSessionAlert,
    variables: sessionAlertVariables(workflowId),
    data: { sessionAlert },
  });
};

export const dismissSessionAlert = (client, workflowId, { key } = {}) => {
  if (key) {
    const data = client.readQuery({
      query: getSessionAlert,
      variables: sessionAlertVariables(workflowId),
    });

    if (data?.sessionAlert?.key !== key) return;
  }

  writeSessionAlert(client, workflowId, null);
};
