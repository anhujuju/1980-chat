<script setup>
import { computed, ref, useAttrs, onMounted, onUnmounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { INBOX_TYPES } from 'dashboard/helper/inbox';
import { useAlert } from 'dashboard/composables';
import { frontendURL, conversationUrl } from 'dashboard/helper/URLHelper';

import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

const props = defineProps({
  phone: { type: String, default: '' },
  contactId: { type: [String, Number], required: true },
  label: { type: String, default: '' },
  icon: { type: [String, Object, Function], default: '' },
  size: { type: String, default: 'sm' },
  tooltipLabel: { type: String, default: '' },
});

defineOptions({ inheritAttrs: false });
const attrs = useAttrs();
const route = useRoute();
const router = useRouter();
const store = useStore();

const { t } = useI18n();

const dialogRef = ref(null);

const inboxesList = useMapGetter('inboxes/getInboxes');
const contactsUiFlags = useMapGetter('contacts/getUIFlags');

const voiceInboxes = computed(() =>
  (inboxesList.value || []).filter(
    inbox => inbox.channel_type === INBOX_TYPES.VOICE
  )
);
const hasVoiceInboxes = computed(() => voiceInboxes.value.length > 0);

// SIP registrado en este agente (reactivo via eventos)
const sipRegistered = ref(false);
const onSipRegistered   = () => { sipRegistered.value = true; };
const onSipUnregistered = () => { sipRegistered.value = false; };

onMounted(() => {
  if (window.voiceSIPClient && window.voiceSIPClient.isRegistered) {
    sipRegistered.value = true;
  }
  window.addEventListener('sip:registered',   onSipRegistered);
  window.addEventListener('sip:unregistered', onSipUnregistered);
});
onUnmounted(() => {
  window.removeEventListener('sip:registered',   onSipRegistered);
  window.removeEventListener('sip:unregistered', onSipUnregistered);
});

// Mostrar si el agente tiene SIP activo O hay bandeja de voz, y el contacto tiene telefono
const shouldRender = computed(() =>
  (sipRegistered.value || hasVoiceInboxes.value) && !!props.phone
);

const isInitiatingCall = computed(() => {
  return contactsUiFlags.value && contactsUiFlags.value.isInitiatingCall || false;
});

const navigateToConversation = conversationId => {
  const accountId = route.params.accountId;
  if (conversationId && accountId) {
    const path = frontendURL(
      conversationUrl({
        accountId,
        id: conversationId,
      })
    );
    router.push({ path });
  }
};

const startCall = async inboxId => {
  if (isInitiatingCall.value) return;

  const inbox = voiceInboxes.value.find(i => i.id === inboxId);

  if (inbox && inbox.provider === 'sip_generic') {
    try {
      if (window.voiceCallModals) {
        window.voiceCallModals.makeCall(props.phone);
        useAlert(t('CONTACT_PANEL.CALL_INITIATED'));
      } else {
        useAlert('Voice system not initialized');
      }
    } catch (error) {
      useAlert(error && error.message || t('CONTACT_PANEL.CALL_FAILED'));
    }
    return;
  }

  try {
    const response = await store.dispatch('contacts/initiateCall', {
      contactId: props.contactId,
      inboxId,
    });
    useAlert(t('CONTACT_PANEL.CALL_INITIATED'));
    navigateToConversation(response && response.conversation_id);
  } catch (error) {
    const apiError = error && error.message;
    useAlert(apiError || t('CONTACT_PANEL.CALL_FAILED'));
  }
};

const onClick = async () => {
  // SIP registrado: llamar directamente sin necesidad de bandeja
  if (sipRegistered.value && window.voiceCallModals) {
    try {
      window.voiceCallModals.makeCall(props.phone);
    } catch (error) {
      useAlert(error && error.message || t('CONTACT_PANEL.CALL_FAILED'));
    }
    return;
  }
  // Fallback: bandejas de voz legacy
  if (voiceInboxes.value.length > 1) {
    if (dialogRef.value) dialogRef.value.open();
    return;
  }
  if (voiceInboxes.value.length === 1) {
    const [inbox] = voiceInboxes.value;
    await startCall(inbox.id);
  }
};

const onPickInbox = async inbox => {
  if (dialogRef.value) dialogRef.value.close();
  await startCall(inbox.id);
};
</script>

<template>
  <span class="contents">
    <Button
      v-if="shouldRender"
      v-tooltip.top-end="tooltipLabel || null"
      v-bind="attrs"
      :disabled="isInitiatingCall"
      :is-loading="isInitiatingCall"
      :label="label"
      :icon="icon"
      :size="size"
      @click="onClick"
    />

    <Dialog
      v-if="shouldRender && voiceInboxes.length > 1"
      ref="dialogRef"
      :title="$t('CONTACT_PANEL.VOICE_INBOX_PICKER.TITLE')"
      show-cancel-button
      :show-confirm-button="false"
      width="md"
    >
      <div class="flex flex-col gap-2">
        <button
          v-for="inbox in voiceInboxes"
          :key="inbox.id"
          type="button"
          class="flex items-center justify-between w-full px-4 py-2 text-left rounded-lg hover:bg-n-alpha-2"
          @click="onPickInbox(inbox)"
        >
          <div class="flex items-center gap-2">
            <span class="i-ri-phone-fill text-n-slate-10" />
            <span class="text-sm text-n-slate-12">{{ inbox.name }}</span>
          </div>
          <span v-if="inbox.phone_number" class="text-xs text-n-slate-10">
            {{ inbox.phone_number }}
          </span>
        </button>
      </div>
    </Dialog>
  </span>
</template>
