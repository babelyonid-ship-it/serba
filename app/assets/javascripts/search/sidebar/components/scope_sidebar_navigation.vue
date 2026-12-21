<script>
// eslint-disable-next-line no-restricted-imports
import { mapGetters } from 'vuex';
import NavItem from '~/super_sidebar/components/nav_item.vue';
import { NAV_LINK_DEFAULT_CLASSES, NAV_LINK_COUNT_DEFAULT_CLASSES } from '../constants';

export default {
  name: 'ScopeSidebarNavigation',
  components: {
    NavItem,
  },
  computed: {
    ...mapGetters(['navigationItems']),
  },
  NAV_LINK_DEFAULT_CLASSES,
  NAV_LINK_COUNT_DEFAULT_CLASSES,
};
</script>

<template>
  <nav data-testid="search-filter" class="gl-relative gl-py-2">
    <ul class="gl-list-none gl-px-2">
      <template v-for="item in navigationItems">
        <nav-item :key="`navItem-${item.id}`" :item="item" />
      </template>
    </ul>
  </nav>
</template>
