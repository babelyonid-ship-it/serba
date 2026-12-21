import MockAdapter from 'axios-mock-adapter';
import axios from '~/lib/utils/axios_utils';
import PdfExportButton from './pdf_export_button.vue';
import { withPinia } from './charts/decorators';

export default {
  component: PdfExportButton,
  title: 'ee/security_dashboard/components/pdf_export_button',
  decorators: [withPinia],
};

const endpoint = '/vulnerability_exports?export_format=pdf';
const dashboardType = 'project';

const createTemplate =
  (postReply, { clickOnMount = false } = {}) =>
  (args, { argTypes }) => ({
    components: { PdfExportButton },
    provide: {
      vulnerabilitiesPdfExportEndpoint: endpoint,
      dashboardType,
    },
    props: Object.keys(argTypes),
    created() {
      this.mock = new MockAdapter(axios, { onNoMatch: 'passthrough' });
      this.mock.onPost(endpoint).reply(postReply);
    },
    async mounted() {
      if (!clickOnMount) return;

      await this.$nextTick();
      this.$el.querySelector('button').click();
    },
    beforeUnmount() {
      this.mock.restore();
    },
    template: '<div><pdf-export-button v-bind="$props" /></div>',
  });

export const Default = createTemplate(() => [200, {}]).bind({});

// The request never resolves, so the button stays in its loading state.
export const Exporting = createTemplate(() => new Promise(() => {}), { clickOnMount: true }).bind(
  {},
);
Exporting.parameters = {
  docs: {
    // Both stories mock the global axios, so the docs page renders this one in its own iframe.
    story: { inline: false },
  },
};
