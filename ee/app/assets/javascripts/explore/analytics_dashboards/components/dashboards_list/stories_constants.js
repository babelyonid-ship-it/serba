import createMockApollo from 'helpers/mock_apollo_helper';
import deleteCustomDashboardMutation from './delete_custom_dashboard.mutation.graphql';

export const deleteDashboardResponse = (errors = []) => ({
  data: { deleteCustomDashboard: { errors } },
});

export const createDeleteDashboardApollo = (
  handler = () => Promise.resolve(deleteDashboardResponse()),
) => createMockApollo([[deleteCustomDashboardMutation, handler]]);
