import { STATUSES } from '~/import_entities/constants';
import {
  isFinished,
  isAvailableForImport,
  isProjectCreationAllowed,
} from '~/import_entities/import_groups/utils';

const FINISHED_STATUSES = [STATUSES.FINISHED, STATUSES.FAILED, STATUSES.TIMEOUT, STATUSES.CANCELED];
const OTHER_STATUSES = Object.values(STATUSES).filter(
  (status) => !FINISHED_STATUSES.includes(status),
);
describe('Direct transfer status utils', () => {
  describe('isFinished', () => {
    describe.each(FINISHED_STATUSES.map((s) => [s]))('when import status is %s', (status) => {
      it('reports group as finished', () => {
        expect(isFinished({ progress: { status } })).toBe(true);
      });
    });

    describe.each(OTHER_STATUSES.map((s) => [s]))('when import status is %s', (status) => {
      it('does not report group as finished', () => {
        expect(isFinished({ progress: { status } })).toBe(false);
      });
    });

    describe('when there is no progress', () => {
      it('does not report group as finished', () => {
        expect(isFinished({ progress: null })).toBe(false);
      });
    });

    describe('when status is unknown', () => {
      it('does not report group as finished', () => {
        expect(isFinished({ progress: { status: 'weird' } })).toBe(false);
      });
    });
  });

  describe('isAvailableForImport', () => {
    describe.each(FINISHED_STATUSES.map((s) => [s]))('when status is %s', (status) => {
      it('reports group as available for import', () => {
        expect(isAvailableForImport({ progress: { status } })).toBe(true);
      });
    });

    describe.each(OTHER_STATUSES.map((s) => [s]))('when status is %s', (status) => {
      it('does not report group as available for import', () => {
        expect(isAvailableForImport({ progress: { status } })).toBe(false);
      });
    });

    describe('when there is no progress', () => {
      it('reports group as available for import', () => {
        expect(isAvailableForImport({ progress: null })).toBe(true);
      });
    });

    describe('when status is unknown', () => {
      it('does not report group as available for import', () => {
        expect(isAvailableForImport({ progress: { status: 'weird' } })).toBe(false);
      });
    });
  });

  describe('isProjectCreationAllowed', () => {
    describe.each`
      projectCreationLevel | expected
      ${null}              | ${false}
      ${'noone'}           | ${false}
      ${'developer'}       | ${true}
      ${'maintainer'}      | ${true}
    `(
      'when projectCreationLevel is $projectCreationLevel',
      ({ projectCreationLevel, expected }) => {
        it('returns the expected value', () => {
          expect(isProjectCreationAllowed({ projectCreationLevel })).toBe(expected);
        });
      },
    );

    describe('when "No parent" is selected', () => {
      it('returns true', () => {
        expect(isProjectCreationAllowed({ fullPath: '' })).toBe(true);
      });
    });
  });
});
