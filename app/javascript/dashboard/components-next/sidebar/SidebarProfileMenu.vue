<script setup>
import { computed, ref, onMounted, onUnmounted } from 'vue';
import Auth from 'dashboard/api/auth';
import { useMapGetter } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import Avatar from 'next/avatar/Avatar.vue';
import SidebarProfileMenuStatus from './SidebarProfileMenuStatus.vue';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';

import {
  DropdownContainer,
  DropdownBody,
  DropdownSeparator,
  DropdownItem,
  DropdownSection,
} from 'next/dropdown-menu/base';
import CustomBrandPolicyWrapper from '../../components/CustomBrandPolicyWrapper.vue';

const emit = defineEmits(['close', 'openKeyShortcutModal']);

defineOptions({
  inheritAttrs: false,
});

const { t } = useI18n();

const currentUser = useMapGetter('getCurrentUser');
const currentUserAvailability = useMapGetter('getCurrentUserAvailability');
const accountId = useMapGetter('getCurrentAccountId');
const globalConfig = useMapGetter('globalConfig/get');
const isFeatureEnabledonAccount = useMapGetter(
  'accounts/isFeatureEnabledonAccount'
);

// --- Estado SIP ---
const sipRegistered = ref(false);
const sipConfigured = ref(false);
const sipExtension  = ref('');

const sipStatusLabel = computed(() => {
  if (sipRegistered.value)  return `SIP · ${sipExtension.value}`;
  if (sipConfigured.value)  return 'SIP · conectando…';
  return 'Configurar teléfono SIP';
});

const sipDotClass = computed(() => {
  if (sipRegistered.value) return 'bg-n-teal-9';
  if (sipConfigured.value) return 'bg-n-amber-9';
  return 'bg-n-slate-7';
});

const onSipRegistered = e => {
  sipRegistered.value = true;
  sipConfigured.value = true;
  sipExtension.value  = e.detail?.userInfo?.extension || sipExtension.value;
};
const onSipUnregistered   = () => { sipRegistered.value = false; };
const onSipNotConfigured  = () => { sipRegistered.value = false; sipConfigured.value = false; };

const openSipConfig = () => {
  window.dispatchEvent(new CustomEvent('voice:openSipConfig'));
};

onMounted(() => {
  try {
    const cu  = currentUser.value;
    const aid = accountId.value;
    if (cu?.id && aid) {
      const stored = JSON.parse(localStorage.getItem(`vc_sip_${aid}_${cu.id}`) || 'null');
      if (stored?.extension && stored?.password) {
        sipConfigured.value = true;
        sipExtension.value  = stored.extension;
      }
    }
  } catch {
    // no action needed
  }
  if (window.voiceSIPClient?.isRegistered) sipRegistered.value = true;
  window.addEventListener('sip:registered',        onSipRegistered);
  window.addEventListener('sip:unregistered',      onSipUnregistered);
  window.addEventListener('voice:sipNotConfigured', onSipNotConfigured);
});

onUnmounted(() => {
  window.removeEventListener('sip:registered',        onSipRegistered);
  window.removeEventListener('sip:unregistered',      onSipUnregistered);
  window.removeEventListener('voice:sipNotConfigured', onSipNotConfigured);
});

const showChatSupport = computed(() => {
  return (
    isFeatureEnabledonAccount.value(
      accountId.value,
      FEATURE_FLAGS.CONTACT_CHATWOOT_SUPPORT_TEAM
    ) && globalConfig.value.chatwootInboxToken
  );
});

const menuItems = computed(() => {
  return [
    {
      show: showChatSupport.value,
      showOnCustomBrandedInstance: false,
      label: t('SIDEBAR_ITEMS.CONTACT_SUPPORT'),
      icon: 'i-lucide-life-buoy',
      click: () => {
        window.$chatwoot.toggle();
      },
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.KEYBOARD_SHORTCUTS'),
      icon: 'i-lucide-keyboard',
      click: () => {
        emit('openKeyShortcutModal');
      },
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.PROFILE_SETTINGS'),
      icon: 'i-lucide-user-pen',
      link: { name: 'profile_settings_index' },
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.APPEARANCE'),
      icon: 'i-lucide-palette',
      click: () => {
        const ninja = document.querySelector('ninja-keys');
        ninja.open({ parent: 'appearance_settings' });
      },
    },
    {
      show: true,
      showOnCustomBrandedInstance: false,
      label: t('SIDEBAR_ITEMS.DOCS'),
      icon: 'i-lucide-book',
      link: 'https://www.chatwoot.com/hc/user-guide/en',
      nativeLink: true,
      target: '_blank',
    },
    {
      show: true,
      showOnCustomBrandedInstance: false,
      label: t('SIDEBAR_ITEMS.CHANGELOG'),
      icon: 'i-lucide-scroll-text',
      link: 'https://www.chatwoot.com/changelog/',
      nativeLink: true,
      target: '_blank',
    },
    {
      show: currentUser.value.type === 'SuperAdmin',
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.SUPER_ADMIN_CONSOLE'),
      icon: 'i-lucide-castle',
      link: '/super_admin',
      nativeLink: true,
      target: '_blank',
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.LOGOUT'),
      icon: 'i-lucide-power',
      click: Auth.logout,
    },
  ];
});

const allowedMenuItems = computed(() => {
  return menuItems.value.filter(item => item.show);
});
</script>

<template>
  <DropdownContainer class="relative w-full min-w-0" @close="emit('close')">
    <template #trigger="{ toggle, isOpen }">
      <button
        class="flex gap-2 items-center p-1 w-full text-left rounded-lg cursor-pointer hover:bg-n-alpha-1"
        :class="{ 'bg-n-alpha-1': isOpen }"
        @click="toggle"
      >
        <div class="relative flex-shrink-0">
          <Avatar
            :size="32"
            :name="currentUser.available_name"
            :src="currentUser.avatar_url"
            :status="currentUserAvailability"
            rounded-full
          />
          <!-- Indicador SIP (punto pequeño sobre el avatar) -->
          <span
            class="absolute -bottom-0.5 -right-0.5 size-2.5 rounded-full border-2 border-n-solid-2"
            :class="sipDotClass"
          />
        </div>
        <div class="min-w-0">
          <div class="text-sm font-medium leading-4 truncate text-n-slate-12">
            {{ currentUser.available_name }}
          </div>
          <div class="text-xs truncate text-n-slate-11">
            {{ currentUser.email }}
          </div>
        </div>
      </button>
    </template>
    <DropdownBody class="bottom-12 z-50 mb-2 w-80 ltr:left-0 rtl:right-0">
      <SidebarProfileMenuStatus />
      <DropdownSeparator />
      <!-- Elemento SIP -->
      <DropdownSection>
        <button
          type="button"
          class="flex items-center w-full gap-2.5 px-3 py-2 rounded-lg text-sm cursor-pointer text-left hover:bg-n-alpha-2"
          @click="openSipConfig"
        >
          <span class="size-2 rounded-full flex-shrink-0" :class="sipDotClass" />
          <span class="flex-1 truncate" :class="sipRegistered ? 'text-n-teal-11 font-medium' : 'text-n-slate-11'">
            {{ sipStatusLabel }}
          </span>
          <span class="i-lucide-settings size-3.5 text-n-slate-9 flex-shrink-0" />
        </button>
      </DropdownSection>
      <DropdownSeparator />
      <template v-for="item in allowedMenuItems" :key="item.label">
        <CustomBrandPolicyWrapper
          :show-on-custom-branded-instance="item.showOnCustomBrandedInstance"
        >
          <DropdownItem v-if="item.show" v-bind="item" />
        </CustomBrandPolicyWrapper>
      </template>
    </DropdownBody>
  </DropdownContainer>
</template>
