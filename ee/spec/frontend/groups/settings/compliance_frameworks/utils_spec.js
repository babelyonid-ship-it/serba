import MockAdapter from 'axios-mock-adapter';
import * as Utils from 'ee/groups/settings/compliance_frameworks/utils';
import axios from '~/lib/utils/axios_utils';
import {
  HTTP_STATUS_NO_CONTENT,
  HTTP_STATUS_NOT_FOUND,
  HTTP_STATUS_OK,
} from '~/lib/utils/http_status';

const GET_RAW_FILE_ENDPOINT =
  /\/api\/(.*)\/projects\/bar%2Fbaz\/repository\/files\/foo\.ya?ml\/raw/;

describe('Utils', () => {
  let mock;

  beforeEach(() => {
    mock = new MockAdapter(axios);
  });

  afterEach(() => {
    mock.restore();
  });

  describe('injectIdIntoEditPath', () => {
    describe.each`
      path                          | id           | output
      ${'group/framework/abc/edit'} | ${1}         | ${''}
      ${'group/framework/id/edit'}  | ${undefined} | ${''}
      ${'group/framework/id/edit'}  | ${null}      | ${''}
      ${'group/framework/id/edit'}  | ${'abc'}     | ${''}
      ${'group/framework/id/edit'}  | ${'1'}       | ${'group/framework/1/edit'}
      ${'group/framework/id/edit'}  | ${1}         | ${'group/framework/1/edit'}
    `('when $path and $id are given', ({ path, id, output }) => {
      it('returns the expected output', () => {
        expect(Utils.injectIdIntoEditPath(path, id)).toStrictEqual(output);
      });
    });
  });

  describe('initialiseFormData', () => {
    it('returns the initial form data object', () => {
      expect(Utils.initialiseFormData()).toStrictEqual({
        name: null,
        description: null,
        pipelineConfigurationFullPath: null,
        color: null,
        projects: null,
      });
    });
  });

  describe('getSubmissionParams', () => {
    const baseFormData = {
      name: 'a',
      description: 'b',
      color: '#000',
      default: false,
      projects: {
        addProjects: [],
        removeProjects: [],
      },
    };

    describe.each([true, false])(
      'when pipelineConfigurationFullPath is undefined and pipelineConfigurationFullPathEnabled is %s',
      (enabled) => {
        it('returns the initial object', () => {
          expect(Utils.getSubmissionParams(baseFormData, enabled)).toStrictEqual(baseFormData);
        });
      },
    );

    describe.each`
      pipelineConfigurationFullPath | pipelineConfigurationFullPathEnabled
      ${'a/b'}                      | ${true}
      ${null}                       | ${true}
      ${'a/b'}                      | ${false}
      ${null}                       | ${false}
    `(
      'when pipelineConfigurationFullPathEnabled is $pipelineConfigurationFullPathEnabled',
      ({ pipelineConfigurationFullPath, pipelineConfigurationFullPathEnabled }) => {
        it('returns the correct object', () => {
          const formData = Utils.getSubmissionParams(
            { ...baseFormData, pipelineConfigurationFullPath },
            pipelineConfigurationFullPathEnabled,
          );

          if (pipelineConfigurationFullPathEnabled) {
            expect(formData).toStrictEqual({ ...baseFormData, pipelineConfigurationFullPath });
          } else {
            expect(formData).toStrictEqual(baseFormData);
          }
        });
      },
    );

    describe('when formData.projects has nodes, addProjects, and removeProjects', () => {
      it('only includes addProjects and removeProjects', () => {
        const formDataWithNodes = {
          ...baseFormData,
          projects: {
            nodes: [{ id: 1, name: 'Project 1' }],
            addProjects: [2, 3],
            removeProjects: [4, 5],
          },
        };

        const result = Utils.getSubmissionParams(formDataWithNodes, false);

        expect(result.projects).toStrictEqual({
          addProjects: [2, 3],
          removeProjects: [4, 5],
        });
        expect(result.projects.nodes).toBeUndefined();
      });
    });
  });

  describe('getPipelineConfigurationPathParts', () => {
    describe.each`
      path                 | parts
      ${''}                | ${{ file: undefined, group: undefined, project: undefined }}
      ${'abc'}             | ${{ file: undefined, group: undefined, project: undefined }}
      ${'foo@bar/baz'}     | ${{ file: undefined, group: undefined, project: undefined }}
      ${'foo.pdf@bar/baz'} | ${{ file: undefined, group: undefined, project: undefined }}
      ${'foo.yml@bar/baz'} | ${{ file: 'foo.yml', group: 'bar', project: 'baz' }}
    `('when $path is given', ({ path, parts }) => {
      it('returns the correct object', () => {
        expect(Utils.getPipelineConfigurationPathParts(path)).toStrictEqual(parts);
      });
    });
  });

  describe('validatePipelineConfirmationFormat', () => {
    describe.each`
      path                  | valid
      ${null}               | ${false}
      ${''}                 | ${false}
      ${'abc'}              | ${false}
      ${'foo@bar/baz'}      | ${false}
      ${'foo.pdf@bar/baz'}  | ${false}
      ${'foo.yaml@bar/baz'} | ${true}
      ${'foo.yml@bar/baz'}  | ${true}
    `('when path is $path', ({ path, valid }) => {
      it('validates to the expected result', () => {
        expect(Utils.validatePipelineConfirmationFormat(path)).toBe(valid);
      });
    });
  });

  describe('fetchPipelineConfigurationFileExists', () => {
    describe.each`
      path                  | returns
      ${''}                 | ${false}
      ${'abc'}              | ${false}
      ${'foo@bar/baz'}      | ${false}
      ${'foo.pdf@bar/baz'}  | ${false}
      ${'foo.yaml@bar/baz'} | ${true}
      ${'foo.yml@bar/baz'}  | ${true}
    `('when the path is $path', ({ path, returns }) => {
      beforeEach(() => {
        mock
          .onGet(GET_RAW_FILE_ENDPOINT)
          .reply(returns ? HTTP_STATUS_OK : HTTP_STATUS_NOT_FOUND, {});
      });

      it('returns the expected result', async () => {
        expect(await Utils.fetchPipelineConfigurationFileExists(path)).toBe(returns);
      });
    });

    describe.each`
      response                  | returns
      ${HTTP_STATUS_OK}         | ${true}
      ${HTTP_STATUS_NO_CONTENT} | ${false}
      ${HTTP_STATUS_NOT_FOUND}  | ${false}
    `('when the response is $response', ({ response, returns }) => {
      beforeEach(() => {
        mock.onGet(GET_RAW_FILE_ENDPOINT).reply(response, {});
      });

      it('returns the expected result', async () => {
        expect(await Utils.fetchPipelineConfigurationFileExists('foo.yml@bar/baz')).toBe(returns);
      });
    });
  });
});
