import { setWindowLocation } from '@gitlab/frontend-tests/utils';

export default (url) => setWindowLocation(url, { jsdom: global.jsdom });
