import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import OfflineTransferImportHistoryApp from '~/import/offline_transfer/import/history/app.vue';

export const initOfflineTransferImportHistory = () => {
  const el = document.getElementById('js-offline-transfer-import-history');

  if (!el) return null;

  return initVueApp({
    el,
    name: 'OfflineTransferImportHistoryRoot',
    component: OfflineTransferImportHistoryApp,
  });
};
