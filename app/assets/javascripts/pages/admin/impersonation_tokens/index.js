import {
  initAccessTokenTableApp,
  initExpiresAtField,
  initNewAccessTokenApp,
  initSharedAccessTokenApp,
} from '~/access_tokens';
import { initAdminUserActions, initDeleteUserModals } from '~/admin/users';
import initConfirmModal from '~/confirm_modal';

initAccessTokenTableApp();
initExpiresAtField();
initNewAccessTokenApp();
initSharedAccessTokenApp({ tokenType: 'impersonation' });
initAdminUserActions();
initDeleteUserModals();
initConfirmModal();
