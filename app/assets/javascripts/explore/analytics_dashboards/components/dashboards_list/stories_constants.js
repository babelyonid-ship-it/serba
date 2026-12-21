import createMockApollo from 'helpers/mock_apollo_helper';

// FOSS twin of the EE helper: there is no delete mutation in FOSS, so the mock is a no-op.
export const createDeleteDashboardApollo = () => createMockApollo([]);
