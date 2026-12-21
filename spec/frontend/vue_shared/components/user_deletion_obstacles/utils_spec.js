import { OBSTACLE_TYPES } from '~/vue_shared/components/user_deletion_obstacles/constants';
import { parseUserDeletionObstacles } from '~/vue_shared/components/user_deletion_obstacles/utils';

describe('parseUserDeletionObstacles', () => {
  const mockObstacles = [{ name: 'Obstacle' }];
  const expectedSchedule = { name: 'Obstacle', type: OBSTACLE_TYPES.oncallSchedules };
  const expectedPolicy = { name: 'Obstacle', type: OBSTACLE_TYPES.escalationPolicies };

  it('returns no obstacles for an unavailable user', () => {
    expect(parseUserDeletionObstacles()).toHaveLength(0);
  });

  it('returns no obstacles for a user without obstacle data', () => {
    expect(parseUserDeletionObstacles({})).toHaveLength(0);
  });

  it('returns no obstacles for a user with empty obstacle lists', () => {
    const input = { oncallSchedules: [], escalationPolicies: [] };

    expect(parseUserDeletionObstacles(input)).toHaveLength(0);
  });

  it('returns obstacles with type for a user in on-call schedules', () => {
    const input = { oncallSchedules: mockObstacles, escalationPolicies: [] };
    const expectedOutput = [expectedSchedule];

    expect(parseUserDeletionObstacles(input)).toEqual(expectedOutput);
  });

  it('returns obstacles with type for a user in escalation policies', () => {
    const input = { oncallSchedules: [], escalationPolicies: mockObstacles };
    const expectedOutput = [expectedPolicy];

    expect(parseUserDeletionObstacles(input)).toEqual(expectedOutput);
  });

  it('returns obstacles with type for a user with every obstacle type', () => {
    const input = { oncallSchedules: mockObstacles, escalationPolicies: mockObstacles };
    const expectedOutput = [expectedSchedule, expectedPolicy];

    expect(parseUserDeletionObstacles(input)).toEqual(expectedOutput);
  });
});
