<script setup>
import { ref, computed, watch } from 'vue';
import { useVuelidate } from '@vuelidate/core';
import { required, url } from '@vuelidate/validators';
import { useAlert } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';

import NextInput from 'dashboard/components-next/input/Input.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import SettingsSection from 'dashboard/components/SettingsSection.vue';

const props = defineProps({
  inbox: {
    type: Object,
    required: true,
  },
});

const emit = defineEmits(['update']);

const { t } = useI18n();

const config = ref({
  api_url: '',
  username: '',
  password: '',
  extension: '',
  line_id: '',
  context: 'default',
  webhook_url: '',
});

const isUpdating = ref(false);

const rules = {
  api_url: { required, url },
  username: { required },
  password: { required },
};

const v$ = useVuelidate(rules, config);

const webhookInfo = computed(() => {
  const baseUrl = window.location.origin;
  const digits = props.inbox.phone_number?.replace(/^\+/, '') || '';
  return {
    callUrl: `${baseUrl}/wazo/voice/call/${digits}`,
    statusUrl: `${baseUrl}/wazo/voice/status/${digits}`,
  };
});

watch(
  () => props.inbox,
  inbox => {
    if (inbox?.provider_config) {
      config.value = {
        api_url: inbox.provider_config.api_url || '',
        username: inbox.provider_config.username || '',
        password: inbox.provider_config.password || '',
        extension: inbox.provider_config.extension || '',
        line_id: inbox.provider_config.line_id || '',
        context: inbox.provider_config.context || 'default',
        webhook_url: inbox.provider_config.webhook_url || '',
      };
    }
  },
  { immediate: true }
);

const updateSettings = async () => {
  const isValid = await v$.value.$validate();
  if (!isValid) {
    useAlert(t('INBOX_MGMT.CHANNELS.VOICE.WAZO.VALIDATION_ERROR'));
    return;
  }

  isUpdating.value = true;

  try {
    const payload = {
      id: props.inbox.id,
      formData: false,
      channel: {
        provider_config: config.value,
      },
    };

    await window.$store.dispatch('inboxes/updateInbox', payload);
    useAlert(t('INBOX_MGMT.CHANNELS.VOICE.WAZO.UPDATE_SUCCESS'));
    emit('update');
  } catch (error) {
    useAlert(
      error?.message || t('INBOX_MGMT.CHANNELS.VOICE.WAZO.UPDATE_ERROR')
    );
  } finally {
    isUpdating.value = false;
  }
};

const copyToClipboard = text => {
  navigator.clipboard.writeText(text);
  useAlert(t('INBOX_MGMT.CHANNELS.VOICE.WAZO.COPIED'));
};
</script>

<template>
  <div class="flex flex-col gap-6">
    <SettingsSection
      :title="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.API_SETTINGS')"
      :sub-title="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.API_SETTINGS_DESCRIPTION')"
    >
      <div class="flex flex-col gap-4">
        <NextInput
          v-model="config.api_url"
          :label="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.API_URL')"
          :placeholder="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.API_URL_PLACEHOLDER')"
          :error="v$.api_url.$error ? v$.api_url.$errors[0].$message : ''"
          required
        />

        <NextInput
          v-model="config.username"
          :label="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.USERNAME')"
          :placeholder="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.USERNAME_PLACEHOLDER')"
          :error="v$.username.$error ? v$.username.$errors[0].$message : ''"
          required
        />

        <NextInput
          v-model="config.password"
          type="password"
          :label="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.PASSWORD')"
          :placeholder="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.PASSWORD_PLACEHOLDER')"
          :error="v$.password.$error ? v$.password.$errors[0].$message : ''"
          required
        />
      </div>
    </SettingsSection>

    <SettingsSection
      :title="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.TRUNK_SETTINGS')"
      :sub-title="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.TRUNK_SETTINGS_DESCRIPTION')"
    >
      <div class="flex flex-col gap-4">
        <NextInput
          v-model="config.extension"
          :label="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.EXTENSION')"
          :placeholder="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.EXTENSION_PLACEHOLDER')"
        />

        <NextInput
          v-model="config.line_id"
          :label="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.LINE_ID')"
          :placeholder="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.LINE_ID_PLACEHOLDER')"
        />

        <NextInput
          v-model="config.context"
          :label="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.CONTEXT')"
          :placeholder="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.CONTEXT_PLACEHOLDER')"
        />
      </div>
    </SettingsSection>

    <SettingsSection
      :title="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.WEBHOOK_SETTINGS')"
      :sub-title="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.WEBHOOK_SETTINGS_DESCRIPTION')"
    >
      <div class="flex flex-col gap-4">
        <div class="p-4 bg-n-slate-2 rounded-lg">
          <p class="text-sm font-medium text-n-slate-12 mb-2">
            {{ $t('INBOX_MGMT.CHANNELS.VOICE.WAZO.CALL_WEBHOOK') }}
          </p>
          <div class="flex gap-2 items-center">
            <code class="flex-1 p-2 text-xs bg-n-slate-1 rounded text-n-slate-11 break-all">
              {{ webhookInfo.callUrl }}
            </code>
            <NextButton
              size="sm"
              variant="smooth"
              icon="i-lucide-copy"
              @click="copyToClipboard(webhookInfo.callUrl)"
            />
          </div>
        </div>

        <div class="p-4 bg-n-slate-2 rounded-lg">
          <p class="text-sm font-medium text-n-slate-12 mb-2">
            {{ $t('INBOX_MGMT.CHANNELS.VOICE.WAZO.STATUS_WEBHOOK') }}
          </p>
          <div class="flex gap-2 items-center">
            <code class="flex-1 p-2 text-xs bg-n-slate-1 rounded text-n-slate-11 break-all">
              {{ webhookInfo.statusUrl }}
            </code>
            <NextButton
              size="sm"
              variant="smooth"
              icon="i-lucide-copy"
              @click="copyToClipboard(webhookInfo.statusUrl)"
            />
          </div>
        </div>

        <NextInput
          v-model="config.webhook_url"
          :label="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.CUSTOM_WEBHOOK')"
          :placeholder="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.CUSTOM_WEBHOOK_PLACEHOLDER')"
          :help-text="$t('INBOX_MGMT.CHANNELS.VOICE.WAZO.CUSTOM_WEBHOOK_HELP')"
        />
      </div>
    </SettingsSection>

    <div class="flex justify-end">
      <NextButton
        :is-loading="isUpdating"
        :disabled="isUpdating"
        @click="updateSettings"
      >
        {{ $t('INBOX_MGMT.CHANNELS.VOICE.WAZO.SAVE_SETTINGS') }}
      </NextButton>
    </div>
  </div>
</template>
