import { useFakeDate } from 'helpers/fake_date';
import { getSessionProgressItems } from 'ee/ai/duo_agents_platform/utils/session_progress_items';

describe('getSessionProgressItems', () => {
  useFakeDate(2026, 11, 16);

  const createdAt = '2026-12-15T10:00:00Z';
  const recent = '2026-12-15T12:00:00Z';
  const expired = '2026-10-01T12:00:00Z';

  const itemIds = (options) =>
    getSessionProgressItems({
      createdAt,
      updatedAt: recent,
      status: 'RUNNING',
      hasLogs: false,
      showCreatedSession: false,
      ...options,
    }).map(({ id }) => id);

  it.each`
    description                                 | options                                           | ids
    ${'a session without a status yet'}         | ${{ status: null }}                               | ${['creating-session']}
    ${'a running session'}                      | ${{}}                                             | ${['starting-job']}
    ${'a failed session'}                       | ${{ status: 'FAILED' }}                           | ${[]}
    ${'a failed session with the created row'}  | ${{ status: 'FAILED', showCreatedSession: true }} | ${['created-session']}
    ${'a running session with the created row'} | ${{ showCreatedSession: true }}                   | ${['created-session', 'starting-job']}
    ${'a session with logs'}                    | ${{ hasLogs: true }}                              | ${[]}
    ${'a session past the retention period'}    | ${{ updatedAt: expired, status: null }}           | ${[]}
  `('lists $ids for $description', ({ options, ids }) => {
    expect(itemIds(options)).toEqual(ids);
  });

  it('dates the items with the session creation time', () => {
    expect(
      getSessionProgressItems({ createdAt, updatedAt: recent, status: null, hasLogs: false }),
    ).toEqual([expect.objectContaining({ timestamp: createdAt, showUser: false })]);
  });
});
