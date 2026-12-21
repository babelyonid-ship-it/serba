import initApplicationDeleteButtons from '~/admin/applications';
import { initOAuthApplicationSecret } from '~/oauth_application';
import { initOAuthApplicationGranularScopes } from '~/oauth_application/init_granular_scopes_picker';
import { initWebIdeOAuthApplicationCallout } from '~/ide/oauth_application_callout';

initApplicationDeleteButtons();
initOAuthApplicationSecret();
initOAuthApplicationGranularScopes();
initWebIdeOAuthApplicationCallout();
