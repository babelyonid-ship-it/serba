import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import apolloProvider from 'ee_else_ce/invite_members/provider';
import initInviteGroupsModal from '~/invite_members/init_invite_groups_modal';

jest.mock('~/lib/utils/vue3compat/init_vue_app', () => ({
  initVueApp: jest.fn().mockReturnValue({}),
}));

describe('initInviteGroupsModal', () => {
  afterEach(() => {
    resetHTMLFixture();
  });

  it('passes apolloProvider to initVueApp', () => {
    setHTMLFixture(
      '<div class="js-invite-groups-modal" data-access-levels="{}" data-default-access-level="30" data-parent-id="1"></div>',
    );

    initInviteGroupsModal();

    expect(initVueApp).toHaveBeenCalledWith(
      expect.objectContaining({
        name: 'InviteGroupsModalRoot',
        apolloProvider,
      }),
    );
  });
});
