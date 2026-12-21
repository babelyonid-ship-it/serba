import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { USER_POPOVER_DELAY } from '~/vue_shared/components/user_popover/constants';
import initGroupPopovers from '~/group_popovers';

let mockPopovers = [];

jest.mock('~/group_popovers/components/group_popover.vue', () => ({
  name: 'GroupPopover',
  props: ['target', 'groupId', 'groupName'],
  mounted() {
    mockPopovers.push({
      groupId: this.groupId,
      groupName: this.groupName,
      apolloProvider: this.$apolloProvider,
    });
  },
  render: () => null,
}));

describe('Group popovers', () => {
  const hover = (el) => {
    el.dispatchEvent(new MouseEvent('mouseover', { bubbles: true }));
    jest.advanceTimersByTime(USER_POPOVER_DELAY);
  };

  beforeAll(() => {
    // The module adds its document listeners only once.
    window.gon.current_user_id = 7;
    initGroupPopovers();
  });

  beforeEach(() => {
    mockPopovers = [];
    setHTMLFixture(`
      <a class="js-user-link" href="/infra/transport" data-group="22" title="Infra / Transport" id="group">@infra/transport</a>
      <a class="js-user-link" href="/infra/transport" data-group="22" id="group-again">Transport team</a>
      <a class="js-user-link" href="/infra/platform" data-group="23" id="other-group">@infra/platform</a>
      <a class="js-user-link" href="/all" data-group="22" data-author="1" id="all">@all</a>
      <a class="js-user-link" data-user="1" id="user">@root</a>
    `);
  });

  afterEach(() => {
    resetHTMLFixture();
  });

  it('mounts a popover for a group mention, once', () => {
    const link = document.getElementById('group');

    hover(link);
    hover(link);

    expect(mockPopovers).toHaveLength(1);
    expect(mockPopovers[0].groupId).toBe('22');
  });

  it('gives all popovers the same Apollo client, so they share its cache', () => {
    hover(document.getElementById('group'));
    hover(document.getElementById('group-again'));
    hover(document.getElementById('other-group'));

    expect(mockPopovers).toHaveLength(3);
    expect(mockPopovers[0].apolloProvider).toBeDefined();
    expect(new Set(mockPopovers.map(({ apolloProvider }) => apolloProvider)).size).toBe(1);
  });

  it('moves the title into the popover, so no native tooltip shows', () => {
    const link = document.getElementById('group');

    hover(link);

    expect(link.getAttribute('title')).toBe('');
    expect(mockPopovers[0].groupName).toBe('Infra / Transport');
  });

  it.each(['all', 'user'])('does not mount a group popover for the %s link', (id) => {
    hover(document.getElementById(id));

    expect(mockPopovers).toHaveLength(0);
  });
});
