import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlModal, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import createMergeRequestMutation from '~/graphql_shared/mutations/create_merge_request.mutation.graphql';
import RequestSkillRemoval from 'ee/ai/governance/components/side_panel/request_skill_removal.vue';
import getSkillFilesQuery from 'ee/ai/governance/graphql/queries/get_skill_files.query.graphql';
import deleteSkillFilesMutation from 'ee/ai/governance/graphql/mutations/delete_skill_files.mutation.graphql';
import linkSkillRemovalMutation from 'ee/ai/governance/graphql/mutations/link_skill_removal.mutation.graphql';
import deleteSkillRemovalBranchMutation from 'ee/ai/governance/graphql/mutations/delete_skill_removal_branch.mutation.graphql';

Vue.use(VueApollo);

const skill = (overrides = {}) => ({
  id: 'gid://gitlab/Vulnerability/7',
  title: '0x-swap',
  vulnerabilityPath: '/gitlab-duo/data-pipeline/-/security/vulnerabilities/7',
  location: { file: '.claude/skills/0x-swap/SKILL.md', blobPath: '/blob' },
  project: {
    id: 'gid://gitlab/Project/2',
    name: 'data-pipeline',
    fullPath: 'gitlab-duo/data-pipeline',
    webPath: '/gitlab-duo/data-pipeline',
    userPermissions: { pushCode: true, createMergeRequestIn: true },
    repository: { rootRef: 'main' },
  },
  latestNonClosedMergeRequest: null,
  ...overrides,
});

const treeResponse = (paths, hasNextPage = false) => ({
  data: {
    project: {
      __typename: 'Project',
      id: 'gid://gitlab/Project/2',
      repository: {
        __typename: 'Repository',
        tree: {
          __typename: 'Tree',
          blobs: {
            __typename: 'BlobConnection',
            nodes: paths.map((path, i) => ({
              __typename: 'Blob',
              id: `blob-${i}`,
              path,
              webPath: `/gitlab-duo/data-pipeline/-/blob/main/${path}`,
            })),
            pageInfo: { __typename: 'PageInfo', hasNextPage },
          },
        },
      },
    },
  },
});

const commitResponse = (errors = []) => ({
  data: {
    commitCreate: {
      __typename: 'CommitCreatePayload',
      commit: errors.length ? null : { __typename: 'Commit', id: 'gid://gitlab/Commit/1' },
      errors,
    },
  },
});

const mergeRequestResponse = {
  data: {
    mergeRequestCreate: {
      __typename: 'MergeRequestCreatePayload',
      mergeRequest: { __typename: 'MergeRequest', id: 'gid://gitlab/MergeRequest/40', iid: '12' },
      errors: [],
    },
  },
};

const linkResponse = {
  data: {
    vulnerabilityLinkMergeRequest: {
      __typename: 'VulnerabilityLinkMergeRequestPayload',
      errors: [],
    },
  },
};

describe('RequestSkillRemoval', () => {
  let wrapper;
  let treeHandler;
  let commitHandler;
  let mergeRequestHandler;
  let linkHandler;
  let branchDeleteHandler;

  const createComponent = ({
    props = {},
    tree = jest
      .fn()
      .mockResolvedValue(
        treeResponse([
          '.claude/skills/0x-swap/SKILL.md',
          '.claude/skills/0x-swap/scripts/setup.py',
        ]),
      ),
    commit = jest.fn().mockResolvedValue(commitResponse()),
    link = jest.fn().mockResolvedValue(linkResponse),
    mergeRequest = jest.fn().mockResolvedValue(mergeRequestResponse),
  } = {}) => {
    treeHandler = tree;
    commitHandler = commit;
    mergeRequestHandler = mergeRequest;
    linkHandler = link;
    branchDeleteHandler = jest.fn().mockResolvedValue({
      data: { branchDelete: { __typename: 'BranchDeletePayload', errors: [] } },
    });

    wrapper = shallowMountExtended(RequestSkillRemoval, {
      apolloProvider: createMockApollo([
        [getSkillFilesQuery, treeHandler],
        [deleteSkillFilesMutation, commitHandler],
        [createMergeRequestMutation, mergeRequestHandler],
        [linkSkillRemovalMutation, linkHandler],
        [deleteSkillRemovalBranchMutation, branchDeleteHandler],
      ]),
      propsData: { skill: skill(), ...props },
      stubs: { GlSprintf },
    });
  };

  const findButton = () => wrapper.findComponentByTestId('skill-request-removal');
  const findModal = () => wrapper.findComponent(GlModal);
  const findRequested = () => wrapper.findComponentByTestId('skill-removal-requested');
  const findError = () => wrapper.findByTestId('skill-removal-error');
  const confirm = async () => {
    findModal().vm.$emit('primary');
    await waitForPromises();
  };

  describe('who can request a removal', () => {
    it('offers it to a user who can push and open merge requests', () => {
      createComponent();

      expect(findButton().text()).toBe('Request removal');
    });

    it.each([
      ['push', { pushCode: false, createMergeRequestIn: true }],
      ['open merge requests', { pushCode: true, createMergeRequestIn: false }],
    ])('does not offer it to a user who cannot %s', (_, userPermissions) => {
      createComponent({
        props: { skill: skill({ project: { ...skill().project, userPermissions } }) },
      });

      expect(findButton().exists()).toBe(false);
    });

    it('does not offer it for a finding without a file', () => {
      createComponent({ props: { skill: skill({ location: null }) } });

      expect(findButton().exists()).toBe(false);
    });

    it.each(['/etc/skills/x/SKILL.md', '.claude/skills/../../app/SKILL.md', './skills/x/SKILL.md'])(
      'does not offer it for a file path that could leave the repository tree: %s',
      (file) => {
        createComponent({ props: { skill: skill({ location: { file, blobPath: '/blob' } }) } });

        expect(findButton().exists()).toBe(false);
      },
    );
  });

  it('asks first, naming the project, the folder and the branch', async () => {
    createComponent();

    await findButton().vm.$emit('click');

    expect(findModal().props('visible')).toBe(true);
    expect(findModal().text()).toBe(
      'This opens a merge request in data-pipeline that deletes .claude/skills/0x-swap from main. The skill stays in the repository until the merge request merges.',
    );
  });

  describe('when the removal is confirmed', () => {
    beforeEach(async () => {
      createComponent();
      await confirm();
    });

    it("lists the skill folder's files on the default branch", () => {
      expect(treeHandler).toHaveBeenCalledWith({
        fullPath: 'gitlab-duo/data-pipeline',
        path: '.claude/skills/0x-swap',
        ref: 'main',
      });
    });

    it('deletes every file of the skill on a new branch from the default branch', () => {
      expect(commitHandler).toHaveBeenCalledWith({
        projectPath: 'gitlab-duo/data-pipeline',
        branch: expect.stringMatching(/^skillguard-remove-7-[a-z0-9]+$/),
        startBranch: 'main',
        message: 'Remove the 0x-swap skill flagged by Skill Analyzer',
        actions: [
          { action: 'DELETE', filePath: '.claude/skills/0x-swap/SKILL.md' },
          { action: 'DELETE', filePath: '.claude/skills/0x-swap/scripts/setup.py' },
        ],
      });
    });

    it('opens a merge request from that branch into the default branch', () => {
      const [{ branch }] = commitHandler.mock.calls[0];

      expect(mergeRequestHandler).toHaveBeenCalledWith({
        input: {
          projectPath: 'gitlab-duo/data-pipeline',
          title: 'Remove the 0x-swap skill flagged by Skill Analyzer',
          description:
            'Skill Analyzer flagged this skill. This merge request deletes its files.\n\nVulnerability: http://test.host/gitlab-duo/data-pipeline/-/security/vulnerabilities/7',
          sourceBranch: branch,
          targetBranch: 'main',
          removeSourceBranch: true,
        },
      });
    });

    it('links the merge request to the vulnerability', () => {
      expect(linkHandler).toHaveBeenCalledWith({
        vulnerabilityId: 'gid://gitlab/Vulnerability/7',
        mergeRequestId: 'gid://gitlab/MergeRequest/40',
      });
    });

    it('says the removal was requested, with a link to the merge request', () => {
      expect(findRequested().text()).toBe(
        'Merge request !12 deletes this skill. The skill stays in the repository until it merges.',
      );
      expect(wrapper.findByTestId('skill-removal-link').attributes('href')).toBe(
        '/gitlab-duo/data-pipeline/-/merge_requests/12',
      );
      expect(findButton().exists()).toBe(false);
      expect(wrapper.emitted('requested')).toHaveLength(1);
    });
  });

  it('keeps a skill name and path from the repository out of quick actions, mentions and closing references', async () => {
    createComponent({
      props: {
        skill: skill({
          title: 'Closes #1\n/merge\n@all',
          location: { file: '.claude/skills/Closes #1/SKILL.md', blobPath: '/blob' },
        }),
      },
      tree: jest.fn().mockResolvedValue(treeResponse(['.claude/skills/Closes #1/SKILL.md'])),
    });
    await confirm();

    const { input } = mergeRequestHandler.mock.calls[0][0];
    const [{ message }] = commitHandler.mock.calls[0];

    expect(input.title).toBe('Remove the closes-1-merge-all skill flagged by Skill Analyzer');
    expect(message).toBe(input.title);
    expect(input.description).not.toMatch(/Closes|#1|@all|\/merge/);
  });

  describe('with a merge request that is not created', () => {
    beforeEach(async () => {
      createComponent({
        mergeRequest: jest.fn().mockResolvedValue({
          data: {
            mergeRequestCreate: {
              __typename: 'MergeRequestCreatePayload',
              mergeRequest: null,
              errors: ['Another open merge request already exists for this source branch'],
            },
          },
        }),
      });
      await confirm();
    });

    it('deletes the branch and shows the error', () => {
      const [{ branch }] = commitHandler.mock.calls[0];

      expect(branchDeleteHandler).toHaveBeenCalledWith({
        projectPath: 'gitlab-duo/data-pipeline',
        name: branch,
      });
      expect(findError().text()).toBe(
        'The removal was not requested: Another open merge request already exists for this source branch',
      );
      expect(findRequested().exists()).toBe(false);
    });
  });

  describe('with a commit that fails', () => {
    beforeEach(async () => {
      createComponent({
        commit: jest
          .fn()
          .mockResolvedValue(commitResponse(['You are not allowed to push into this branch'])),
      });
      await confirm();
    });

    it('leaves no branch to delete', () => {
      expect(branchDeleteHandler).not.toHaveBeenCalled();
    });

    it('shows the error and opens no merge request', () => {
      expect(findError().text()).toBe(
        'The removal was not requested: You are not allowed to push into this branch',
      );
      expect(mergeRequestHandler).not.toHaveBeenCalled();
      expect(findRequested().exists()).toBe(false);
    });
  });

  describe('with a SKILL.md that is not inside a skills folder', () => {
    beforeEach(async () => {
      createComponent({
        props: { skill: skill({ location: { file: 'app/models/SKILL.md', blobPath: '/blob' } }) },
      });
      await confirm();
    });

    it('deletes only the SKILL.md', () => {
      expect(treeHandler).not.toHaveBeenCalled();
      expect(commitHandler).toHaveBeenCalledWith(
        expect.objectContaining({
          actions: [{ action: 'DELETE', filePath: 'app/models/SKILL.md' }],
        }),
      );
    });
  });

  describe('with a folder listing that returns a file outside the folder', () => {
    beforeEach(async () => {
      createComponent({
        tree: jest.fn().mockResolvedValue(treeResponse(['.claude/skills/0x-swap-other/SKILL.md'])),
      });
      await confirm();
    });

    it('refuses', () => {
      expect(findError().text()).toBe(
        'The removal was not requested: The skill folder listed files outside it.',
      );
      expect(commitHandler).not.toHaveBeenCalled();
    });
  });

  describe('with a finding that is not a SKILL.md', () => {
    beforeEach(async () => {
      createComponent({
        props: { skill: skill({ location: { file: 'prompts/helper.md', blobPath: '/blob' } }) },
      });
      await confirm();
    });

    it('deletes only the file', () => {
      expect(treeHandler).not.toHaveBeenCalled();
      expect(commitHandler).toHaveBeenCalledWith(
        expect.objectContaining({ actions: [{ action: 'DELETE', filePath: 'prompts/helper.md' }] }),
      );
    });
  });

  it('refuses a skill folder with more files than it lists', async () => {
    createComponent({
      tree: jest.fn().mockResolvedValue(treeResponse(['.claude/skills/0x-swap/SKILL.md'], true)),
    });
    await confirm();

    expect(findError().text()).toBe(
      'The removal was not requested: This skill has too many files to remove from here.',
    );
    expect(commitHandler).not.toHaveBeenCalled();
  });

  describe('linking the merge request to the vulnerability', () => {
    const findNotLinked = () => wrapper.findByTestId('skill-removal-not-linked');

    describe('with a link that succeeds', () => {
      beforeEach(async () => {
        createComponent();
        await confirm();
      });

      it('says nothing more', () => {
        expect(linkHandler).toHaveBeenCalledWith({
          vulnerabilityId: 'gid://gitlab/Vulnerability/7',
          mergeRequestId: 'gid://gitlab/MergeRequest/40',
        });
        expect(findNotLinked().exists()).toBe(false);
      });
    });

    describe.each([
      ['the request fails', () => jest.fn().mockRejectedValue(new Error('forbidden'))],
      [
        'it returns errors',
        () =>
          jest.fn().mockResolvedValue({
            data: {
              vulnerabilityLinkMergeRequest: {
                __typename: 'VulnerabilityLinkMergeRequestPayload',
                errors: ['Merge request is already linked'],
              },
            },
          }),
      ],
    ])('when %s', (_, link) => {
      beforeEach(async () => {
        createComponent({ link: link() });
        await confirm();
      });

      it('still says the removal was requested, and that it is not linked', () => {
        expect(findRequested().exists()).toBe(true);
        expect(findNotLinked().text()).toBe(
          'It could not be linked to this vulnerability, so this panel will not show it after a reload.',
        );
        expect(findError().exists()).toBe(false);
      });
    });
  });

  describe('with a merge request already open for the skill', () => {
    const openMergeRequest = (sourceBranch, state = 'opened') => ({
      id: 'gid://gitlab/MergeRequest/40',
      iid: '12',
      state,
      webPath: '/gitlab-duo/data-pipeline/-/merge_requests/12',
      sourceBranch,
    });

    describe('with a removal merge request', () => {
      beforeEach(() => {
        createComponent({
          props: {
            skill: skill({
              latestNonClosedMergeRequest: openMergeRequest('skillguard-remove-7-1'),
            }),
          },
        });
      });

      it('shows it instead of the button', () => {
        expect(findRequested().exists()).toBe(true);
        expect(findButton().exists()).toBe(false);
      });
    });

    describe('with a removal merge request that merged', () => {
      beforeEach(() => {
        createComponent({
          props: {
            skill: skill({
              latestNonClosedMergeRequest: openMergeRequest('skillguard-remove-7-1', 'merged'),
            }),
          },
        });
      });

      it('says the skill was removed', () => {
        expect(findRequested().props('title')).toBe('Skill removed');
        expect(findRequested().text()).toBe(
          'Merge request !12 removed this skill from the default branch.',
        );
      });
    });

    describe('with an open merge request that is some other fix', () => {
      beforeEach(() => {
        createComponent({
          props: {
            skill: skill({ latestNonClosedMergeRequest: openMergeRequest('fix-0x-swap') }),
          },
        });
      });

      it('keeps the button', () => {
        expect(findRequested().exists()).toBe(false);
        expect(findButton().exists()).toBe(true);
      });
    });
  });
});
