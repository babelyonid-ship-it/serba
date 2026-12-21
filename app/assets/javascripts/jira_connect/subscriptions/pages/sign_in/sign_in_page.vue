<script>
import SignInGitlabCom from './sign_in_gitlab_com.vue';
import SignInGitlabMultiversion from './sign_in_gitlab_multiversion/index.vue';

export default {
  name: 'SignInPage',
  components: { SignInGitlabCom, SignInGitlabMultiversion },
  inject: {
    hasContextJwt: { default: false },
  },
  props: {
    hasSubscriptions: {
      type: Boolean,
      required: true,
    },
    publicKeyStorageEnabled: {
      type: Boolean,
      required: true,
    },
  },
  emits: ['error', 'sign-in-oauth'],
  computed: {
    // A page opened from the Forge admin page cannot change the GitLab version:
    // the Forge page saves the instance URL.
    isOauthSelfManagedEnabled() {
      return this.publicKeyStorageEnabled && !this.hasContextJwt;
    },
  },
};
</script>

<template>
  <sign-in-gitlab-multiversion
    v-if="isOauthSelfManagedEnabled"
    @sign-in-oauth="$emit('sign-in-oauth', $event)"
    @error="$emit('error', $event)"
  />
  <sign-in-gitlab-com
    v-else
    :has-subscriptions="hasSubscriptions"
    @sign-in-oauth="$emit('sign-in-oauth')"
    @error="$emit('error', $event)"
  />
</template>
