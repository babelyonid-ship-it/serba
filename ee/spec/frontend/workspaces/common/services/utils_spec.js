import Visibility from 'visibilityjs';
import {
  getWorkspacesPollInterval,
  isPageVisible,
  isWorkspaceChangingState,
  onPageVisibilityChange,
  populateWorkspacesWithProjectDetails,
} from 'ee/workspaces/common/services/utils';

jest.mock('visibilityjs', () => ({
  hidden: jest.fn().mockReturnValue(false),
  change: jest.fn().mockReturnValue('visibility-change-id'),
  unbind: jest.fn(),
}));

describe('ee/workspaces/common/services/utils', () => {
  describe('isWorkspaceChangingState', () => {
    describe.each`
      desiredState          | actualState            | expected
      ${'Running'}          | ${'CreationRequested'} | ${true}
      ${'Running'}          | ${'Starting'}          | ${true}
      ${'Stopped'}          | ${'Stopping'}          | ${true}
      ${'Terminated'}       | ${'Terminating'}       | ${true}
      ${'Stopped'}          | ${'Running'}           | ${true}
      ${'Terminated'}       | ${'Stopped'}           | ${true}
      ${'RestartRequested'} | ${'Running'}           | ${true}
      ${'Running'}          | ${'Running'}           | ${false}
      ${'Stopped'}          | ${'Stopped'}           | ${false}
      ${'Terminated'}       | ${'Terminated'}        | ${false}
      ${'Running'}          | ${'Failed'}            | ${false}
      ${'Running'}          | ${'Error'}             | ${false}
      ${'Running'}          | ${'Unknown'}           | ${false}
      ${'RestartRequested'} | ${'Failed'}            | ${true}
      ${'RestartRequested'} | ${'Error'}             | ${true}
      ${'RestartRequested'} | ${'Unknown'}           | ${true}
      ${'Terminated'}       | ${'Failed'}            | ${true}
      ${'Terminated'}       | ${'Error'}             | ${true}
      ${'Terminated'}       | ${'Unknown'}           | ${true}
    `(
      'when desired state is $desiredState and actual state is $actualState',
      ({ desiredState, actualState, expected }) => {
        it('returns whether the workspace is changing state', () => {
          expect(isWorkspaceChangingState({ desiredState, actualState })).toBe(expected);
        });
      },
    );
  });

  describe('getWorkspacesPollInterval', () => {
    const CHANGING = { desiredState: 'Stopped', actualState: 'Running' };
    const SETTLED = { desiredState: 'Running', actualState: 'Running' };

    describe.each`
      description                        | workspaces             | pageVisible | expected
      ${'a workspace is changing state'} | ${[SETTLED, CHANGING]} | ${true}     | ${3000}
      ${'every workspace is settled'}    | ${[SETTLED, SETTLED]}  | ${true}     | ${15000}
      ${'there are no workspaces'}       | ${[]}                  | ${true}     | ${15000}
      ${'the page is hidden'}            | ${[SETTLED, CHANGING]} | ${false}    | ${null}
    `('when $description', ({ workspaces, pageVisible, expected }) => {
      it('returns the expected poll interval', () => {
        expect(getWorkspacesPollInterval(workspaces, pageVisible)).toBe(expected);
      });
    });
  });

  describe('isPageVisible', () => {
    describe.each([true, false])('when the page hidden state is the opposite of %s', (visible) => {
      beforeEach(() => {
        Visibility.hidden.mockReturnValue(!visible);
      });

      it('returns the visibility', () => {
        expect(isPageVisible()).toBe(visible);
      });
    });
  });

  describe('onPageVisibilityChange', () => {
    let callback;
    let stopWatching;

    beforeEach(() => {
      callback = jest.fn();
      stopWatching = onPageVisibilityChange(callback);
    });

    describe.each([true, false])('when visibility changes to %s', (visible) => {
      beforeEach(() => {
        Visibility.hidden.mockReturnValue(!visible);
        Visibility.change.mock.calls.at(-1)[0]();
      });

      it('calls the callback with the new visibility', () => {
        expect(callback).toHaveBeenCalledWith(visible);
      });
    });

    it('returns a function that stops listening', () => {
      stopWatching();

      expect(Visibility.unbind).toHaveBeenCalledWith('visibility-change-id');
    });
  });

  describe('populateWorkspacesWithProjectDetails', () => {
    describe('when the workspace references an existing project', () => {
      it('sets the projectName property to the project nameWithNamespace property', () => {
        const workspaces = [
          {
            projectId: 'foo',
          },
        ];
        const projects = [
          {
            id: 'foo',
            nameWithNamespace: 'Foo',
          },
        ];

        expect(populateWorkspacesWithProjectDetails(workspaces, projects)).toEqual([
          {
            projectId: 'foo',
            projectName: 'Foo',
          },
        ]);
      });
    });

    describe('when the workspace references a non existing project', () => {
      it('sets the projectName property to the project id', () => {
        const workspaces = [
          {
            projectId: 'bar',
          },
        ];
        const projects = [
          {
            id: 'foo',
            nameWithNamespace: 'Foo',
          },
        ];

        expect(populateWorkspacesWithProjectDetails(workspaces, projects)).toEqual([
          {
            projectId: 'bar',
            projectName: 'bar',
          },
        ]);
      });
    });
  });
});
