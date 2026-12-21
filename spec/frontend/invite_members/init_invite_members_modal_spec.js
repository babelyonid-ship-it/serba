import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import apolloProvider from 'ee_else_ce/invite_members/provider';
import initInviteMembersModal from '~/invite_members/init_invite_members_modal';

jest.mock('~/lib/utils/vue3compat/init_vue_app', () => ({
  initVueApp: jest.fn().mockReturnValue({}),
}));

describe('initInviteMembersModal', () => {
  afterEach(() => {
    resetHTMLFixture();
  });

  it('passes apolloProvider to initVueApp', () => {
    setHTMLFixture(
      '<div class="js-invite-members-modal" data-access-levels="{}" data-default-access-level="30"></div>',
    );

    initInviteMembersModal();

    expect(initVueApp).toHaveBeenCalledWith(
      expect.objectContaining({
        name: 'InviteMembersModalRoot',
        apolloProvider,
      }),
    );
  });
});
