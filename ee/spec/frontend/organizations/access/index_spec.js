import {
  initOrganizationAccess,
  initOrganizationAccessArtifactRegistry,
} from 'ee/organizations/access';
import { resetHTMLFixture, setHTMLFixture } from 'helpers/fixtures';
import waitForPromises from 'helpers/wait_for_promises';

const ORGANIZATION_GID = 'gid://gitlab/Organizations::Organization/1';
const originalFetch = global.fetch;

const registryData = {
  organization: {
    __typename: 'Organization',
    id: ORGANIZATION_GID,
    artifactCentral: { __typename: 'ArtifactCentral', id: 'namespace-1' },
  },
};

const mockGraphQL = (responseFor) => {
  global.fetch = jest.fn().mockImplementation((_url, { body }) =>
    Promise.resolve({
      ok: true,
      status: 200,
      headers: new Map(),
      text: () => Promise.resolve(JSON.stringify({ data: responseFor(JSON.parse(body)) })),
    }),
  );
};

const findRequest = (name) =>
  global.fetch.mock.calls
    .map(([, { body }]) => JSON.parse(body))
    .find(({ operationName }) => operationName === name);

describe('initOrganizationAccess', () => {
  afterEach(() => {
    global.fetch = originalFetch;
    resetHTMLFixture();
  });

  describe('when the mount element is missing', () => {
    it('returns false', () => {
      expect(initOrganizationAccess()).toBe(false);
    });
  });

  it('mounts the app with the organization path', async () => {
    setHTMLFixture('<div id="js-organization-access" data-organization-path="my-org"></div>');

    initOrganizationAccess();
    await waitForPromises();

    expect(document.body.textContent).toContain('Organization access');
    expect(document.querySelector('a[href="/o/my-org/-/access/artifact-central"]')).not.toBeNull();
  });
});

describe('initOrganizationAccessArtifactRegistry', () => {
  afterEach(() => {
    resetHTMLFixture();
  });

  describe('when the mount element is missing', () => {
    it('returns false', () => {
      expect(initOrganizationAccessArtifactRegistry()).toBe(false);
    });
  });

  describe('with an Artifact Registry', () => {
    const responseFor = ({ operationName }) =>
      operationName === 'getOrganizationAccessArtifactRegistry'
        ? registryData
        : {
            artifactCentralRoleAssignments: {
              __typename: 'ArtifactCentralRoleAssignmentConnection',
              nodes: [],
              pageInfo: { __typename: 'PageInfo', hasNextPage: false, endCursor: null },
            },
          };

    beforeEach(() => {
      mockGraphQL(responseFor);
    });

    afterEach(() => {
      global.fetch = originalFetch;
    });

    it.each`
      dataAttribute                         | shown
      ${' data-can-invite-members="true"'}  | ${true}
      ${' data-can-invite-members="false"'} | ${false}
      ${''}                                 | ${false}
    `(
      'shows the Invite members button: $shown, with "$dataAttribute"',
      async ({ dataAttribute, shown }) => {
        setHTMLFixture(
          `<div id="js-organization-access-artifact-registry" data-organization-path="my-org" data-organization-gid="${ORGANIZATION_GID}"${dataAttribute}></div>`,
        );

        initOrganizationAccessArtifactRegistry();
        await waitForPromises();

        expect(findRequest('getOrganizationAccessArtifactRegistry').variables).toEqual({
          organizationId: ORGANIZATION_GID,
        });
        expect(document.body.textContent.includes('Invite members')).toBe(shown);
      },
    );
  });

  describe('without an Artifact Registry', () => {
    beforeEach(() => {
      global.fetch = jest.fn().mockResolvedValue({
        ok: true,
        status: 200,
        headers: new Map(),
        text: () =>
          Promise.resolve(
            JSON.stringify({
              data: {
                organization: {
                  __typename: 'Organization',
                  id: 'gid://gitlab/Organizations::Organization/1',
                  artifactCentral: null,
                },
              },
            }),
          ),
      });
    });

    afterEach(() => {
      global.fetch = originalFetch;
    });

    it.each`
      dataAttribute                                  | shown
      ${' data-can-set-up-artifact-central="true"'}  | ${true}
      ${' data-can-set-up-artifact-central="false"'} | ${false}
      ${''}                                          | ${false}
    `(
      'shows the Set up Artifact Central button: $shown, with "$dataAttribute"',
      async ({ dataAttribute, shown }) => {
        setHTMLFixture(
          `<div id="js-organization-access-artifact-registry" data-organization-path="my-org" data-organization-gid="gid://gitlab/Organizations::Organization/1"${dataAttribute}></div>`,
        );

        initOrganizationAccessArtifactRegistry();
        await waitForPromises();

        expect(
          document.querySelector('a[href="/o/my-org/-/artifact_central"]')?.textContent.trim(),
        ).toBe(shown ? 'Set up Artifact Central' : undefined);
      },
    );
  });
});
