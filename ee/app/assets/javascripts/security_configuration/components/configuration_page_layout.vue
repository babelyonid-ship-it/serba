<script>
import PageHeading from '~/vue_shared/components/page_heading.vue';
import { glSlotsMixin } from '~/lib/utils/vue3compat/gl_slots_mixin';

export default {
  name: 'ConfigurationPageLayout',
  components: {
    PageHeading,
  },
  mixins: [glSlotsMixin],
};
</script>

<template>
  <article>
    <slot name="alert" />

    <page-heading>
      <template v-if="glSlots().heading" #heading>
        <slot name="heading" />
      </template>

      <template v-if="glSlots().description" #description>
        <slot name="description" />
      </template>

      <template v-if="glSlots().actions" #actions>
        <slot name="actions" />
      </template>
    </page-heading>

    <slot />
  </article>
</template>
