<script>
import EMPTY_SECURE_SVG_URL from '@gitlab/svgs/dist/illustrations/empty-state/empty-secure-md.svg?url';
import DetailLayout from '~/vue_shared/components/detail_layout.vue';
import CommonQuestions from './common_questions.vue';

export default {
  name: 'DependencyFirewallEntryApp',
  components: { DetailLayout, CommonQuestions },
  EMPTY_SECURE_SVG_URL,
};
</script>

<template>
  <detail-layout :heading="s__('DependencyFirewall|Dependency firewall')">
    <section
      class="gl-border gl-flex gl-flex-wrap gl-items-start gl-justify-center gl-gap-x-12 gl-gap-y-7 gl-rounded-lg gl-border-default gl-px-8 gl-py-11"
    >
      <div class="gl-flex gl-max-w-75 gl-grow gl-basis-48 gl-flex-col gl-items-start gl-gap-7">
        <img
          :src="$options.EMPTY_SECURE_SVG_URL"
          :alt="''"
          width="60"
          height="60"
          data-testid="entry-offer-illustration"
        />
        <div class="gl-flex gl-flex-col gl-gap-4">
          <h2 class="gl-heading-1 !gl-m-0">
            {{ s__('DependencyFirewall|Keep risky packages out of your builds') }}
          </h2>
          <p class="gl-m-0 gl-max-w-62 gl-leading-20" data-testid="entry-offer-body">
            {{
              s__(
                "DependencyFirewall|The Dependency Firewall checks each package a build installs against your group's policies: malware, vulnerabilities, licenses, deny and allow lists, and more.",
              )
            }}
          </p>
        </div>
      </div>
      <common-questions class="gl-basis-48" />
    </section>
  </detail-layout>
</template>
