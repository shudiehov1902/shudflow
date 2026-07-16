(function () {
  'use strict';

  const OPT_OUT_KEY = 'shudflow-analytics-opt-out';
  const WEBSITE_ID = document.querySelector('meta[name="umami-website-id"]')?.content?.trim();
  const allowedHosts = new Set(['shudflow.com', 'www.shudflow.com']);

  function readOptOut() {
    try {
      return localStorage.getItem(OPT_OUT_KEY) === '1';
    } catch (error) {
      return true;
    }
  }

  function writeOptOut(enabled) {
    try {
      if (enabled) localStorage.setItem(OPT_OUT_KEY, '1');
      else localStorage.removeItem(OPT_OUT_KEY);
    } catch (error) {
      return false;
    }
    return true;
  }

  function updateOptOutFromQuery() {
    const url = new URL(window.location.href);
    const setting = url.searchParams.get('analytics');
    if (setting === 'off') writeOptOut(true);
    if (setting === 'on') writeOptOut(false);
    if (setting === 'off' || setting === 'on') {
      url.searchParams.delete('analytics');
      history.replaceState(history.state, '', url.pathname + url.search + url.hash);
    }
  }

  function isOptedOut() {
    return readOptOut();
  }

  updateOptOutFromQuery();

  window.shudflowAnalyticsBeforeSend = function (_type, payload) {
    return isOptedOut() ? false : payload;
  };

  window.trackAnalytics = function (name, data) {
    if (isOptedOut() || !name) return false;
    try {
      if (!window.umami || typeof window.umami.track !== 'function') return false;
      window.umami.track(name, data || {});
      return true;
    } catch (error) {
      return false;
    }
  };

  function loadUmami() {
    if (!allowedHosts.has(window.location.hostname) || !WEBSITE_ID || isOptedOut()) return;
    const script = document.createElement('script');
    script.defer = true;
    script.src = 'https://analytics.shudflow.com/script.js';
    script.dataset.websiteId = WEBSITE_ID;
    script.dataset.domains = 'shudflow.com,www.shudflow.com';
    script.dataset.performance = 'true';
    script.dataset.excludeHash = 'true';
    script.dataset.doNotTrack = 'true';
    script.dataset.beforeSend = 'shudflowAnalyticsBeforeSend';
    document.head.appendChild(script);
  }

  function normalizedLanguage(value) {
    return value === 'ua' ? 'uk' : value;
  }

  function calculatorSnapshot() {
    const value = id => Number(document.getElementById(id)?.value || 0);
    const clients = value('clientsInput');
    const averageValue = value('valueInput');
    const nonReturnRate = value('nonreturnInput');
    const recoveryRate = value('recoveryInput');
    const monthlyLost = Math.round(clients * averageValue * nonReturnRate / 100);
    const recoverableMonthly = Math.round(monthlyLost * recoveryRate / 100);
    return {
      clients,
      average_value_eur: averageValue,
      non_return_rate: nonReturnRate,
      recovery_rate: recoveryRate,
      estimated_monthly_lost_eur: monthlyLost,
      estimated_recoverable_monthly_eur: recoverableMonthly,
      estimated_yearly_impact_eur: recoverableMonthly * 12
    };
  }

  function initEvents() {
    const viewedSections = new Set();
    const sectionNames = {
      product: 'product',
      services: 'services',
      calculator: 'calculator',
      industries: 'industries',
      cases: 'workflow_example',
      integrations: 'integrations',
      process: 'process',
      about: 'founder',
      faq: 'faq',
      contact: 'contact'
    };
    const sectionObserver = new IntersectionObserver(entries => {
      entries.forEach(entry => {
        if (!entry.isIntersecting || viewedSections.has(entry.target.id)) return;
        viewedSections.add(entry.target.id);
        window.trackAnalytics('section_view', { section: sectionNames[entry.target.id] });
        sectionObserver.unobserve(entry.target);
      });
    }, { threshold: 0.35 });
    Object.keys(sectionNames).forEach(id => {
      const section = document.getElementById(id);
      if (section) sectionObserver.observe(section);
    });

    const reachedDepths = new Set();
    const onScroll = () => {
      const scrollable = document.documentElement.scrollHeight - window.innerHeight;
      if (scrollable <= 0) return;
      const depth = Math.round(window.scrollY / scrollable * 100);
      [25, 50, 75, 90].forEach(mark => {
        if (depth >= mark && !reachedDepths.has(mark)) {
          reachedDepths.add(mark);
          window.trackAnalytics('scroll_depth', { percent: mark });
        }
      });
    };
    window.addEventListener('scroll', onScroll, { passive: true });

    let calculatorUsed = false;
    const calculator = document.getElementById('calcControls');
    const trackCalculatorUse = () => {
      if (calculatorUsed) return;
      calculatorUsed = true;
      window.trackAnalytics('calculator_interaction');
    };
    calculator?.addEventListener('input', trackCalculatorUse);
    calculator?.addEventListener('click', event => {
      if (event.target.closest('[data-step]')) trackCalculatorUse();
    });

    document.addEventListener('click', event => {
      const language = event.target.closest('.lang');
      if (language) {
        window.trackAnalytics('language_change', {
          language: normalizedLanguage(language.dataset.lang)
        });
      }

      const industry = event.target.closest('#industryTabs .tab');
      if (industry) {
        window.trackAnalytics('industry_select', {
          industry_id: `industry-${Number(industry.dataset.index) + 1}`
        });
      }

      if (event.target.closest('#openWorkflow')) window.trackAnalytics('workflow_open');

      const calculatorCta = event.target.closest('#calculator .telegram-link');
      if (calculatorCta) {
        window.trackAnalytics('calculator_cta_click', calculatorSnapshot());
        window.trackAnalytics('contact_action', { placement: 'calculator', channel: 'telegram_founder' });
      }

      const chatToggle = event.target.closest('#chatToggle');
      if (chatToggle) {
        if (!document.getElementById('chatWidget')?.classList.contains('open')) window.trackAnalytics('chat_open');
        window.trackAnalytics('contact_action', { placement: 'contact_ai', channel: 'website_chat' });
      }

      const founderTelegram = event.target.closest('.contact-path:first-child .telegram-link');
      if (founderTelegram) window.trackAnalytics('contact_action', { placement: 'contact_direct', channel: 'telegram_founder' });

      const telegramBot = event.target.closest('a[href*="shudflow_assistant_bot"]');
      if (telegramBot) window.trackAnalytics('contact_action', { placement: 'contact_ai', channel: 'telegram_bot' });

      const calendly = event.target.closest('a[href*="calendly.com"]');
      if (calendly) window.trackAnalytics('contact_action', { placement: 'contact_call', channel: 'calendly' });

      const contact = event.target.closest('[data-analytics-channel]');
      if (contact) {
        window.trackAnalytics('contact_action', {
          placement: contact.dataset.analyticsPlacement,
          channel: contact.dataset.analyticsChannel
        });
      }
    });

    const nativeFetch = window.fetch.bind(window);
    window.fetch = async function (...args) {
      const url = typeof args[0] === 'string' ? args[0] : args[0]?.url;
      const isChatRequest = url === 'https://n8n-vps.shudflow.com/webhook/shudflow-web-chat';
      if (!isChatRequest) return nativeFetch(...args);
      window.trackAnalytics('chat_message_sent');
      try {
        const response = await nativeFetch(...args);
        if (!response.ok) {
          window.trackAnalytics('chat_error', { type: 'http_error' });
          return response;
        }
        try {
          await response.clone().json();
          window.trackAnalytics('chat_reply_received');
        } catch (error) {
          window.trackAnalytics('chat_error', { type: 'invalid_response' });
        }
        return response;
      } catch (error) {
        window.trackAnalytics('chat_error', { type: 'network_error' });
        throw error;
      }
    };

    const faq = document.getElementById('faqList');
    faq?.addEventListener('click', event => {
      const summary = event.target.closest('summary');
      const details = summary?.closest('details');
      if (!details || details.open) return;
      const index = Array.from(faq.querySelectorAll('details')).indexOf(details);
      if (index >= 0) window.trackAnalytics('faq_open', { question_id: `faq-${String(index + 1).padStart(2, '0')}` });
    });
  }

  loadUmami();
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', initEvents, { once: true });
  } else {
    initEvents();
  }
})();
