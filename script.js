document.addEventListener('DOMContentLoaded', async () => {
  const cfg = window.MICO_CONFIG || {};
  const hasSupabase = Boolean(cfg.SUPABASE_URL && cfg.SUPABASE_ANON_KEY && window.supabase);
  const sb = hasSupabase ? window.supabase.createClient(cfg.SUPABASE_URL, cfg.SUPABASE_ANON_KEY) : null;

  // MENU MOBILE
  const menuBtn = document.getElementById('mobileMenuBtn');
  const navbarInner = document.querySelector('.navbar-inner');
  if (menuBtn && navbarInner) {
    menuBtn.addEventListener('click', () => navbarInner.classList.toggle('open'));
    navbarInner.querySelectorAll('a').forEach((link) => {
      link.addEventListener('click', () => navbarInner.classList.remove('open'));
    });
  }

  // LINK COMMUNITY WHATSAPP SE CONFIGURATO
  const heroCommunityBtn = document.getElementById('heroCommunityBtn');
  if (heroCommunityBtn && cfg.WHATSAPP_INVITE_URL) {
    heroCommunityBtn.href = cfg.WHATSAPP_INVITE_URL;
    heroCommunityBtn.target = '_blank';
    heroCommunityBtn.rel = 'noopener noreferrer';
  }

  // NASCONDI AVVISI DEMO SE SUPABASE È ATTIVO
  if (hasSupabase) {
    document.getElementById('volBackendWarning')?.style.setProperty('display', 'none');
    document.getElementById('orgBackendWarning')?.style.setProperty('display', 'none');
  }

  // CARICAMENTO EVENTI PUBBLICATI DA SUPABASE (SE ATTIVO)
  const eventsListEl = document.getElementById('publicEventsList');
  if (sb && eventsListEl) {
    try {
      const { data: events, error } = await sb
        .from('events')
        .select('*')
        .eq('status', 'pubblicato')
        .order('event_date_iso', { ascending: true });

      if (!error && Array.isArray(events) && events.length > 0) {
        eventsListEl.innerHTML = events.map((ev) => `
          <article class="event-row" data-category="${escapeHtml(ev.category || 'Altro')}">
            <img src="${escapeHtml(ev.image_url || 'assets/event-marathon.webp')}" alt="${escapeHtml(ev.title)}" class="event-thumb">
            <div class="event-info">
              <h3>${escapeHtml(ev.title)}</h3>
              <div class="event-meta">
                <span>📅 ${escapeHtml(ev.event_date_label || 'Data da confermare')}</span>
                <span>📍 ${escapeHtml(ev.location || 'Località da confermare')}</span>
              </div>
            </div>
            <button type="button" class="btn-event-apply" data-event="${escapeHtml(ev.title)}" data-date="${escapeHtml(ev.event_date_label || '')}" data-place="${escapeHtml(ev.location || '')}">Cerca volontari</button>
          </article>
        `).join('');
      }
    } catch (err) {
      console.warn('Fallback eventi statici:', err);
    }
  }

  // FILTRO DISCIPLINE
  document.querySelectorAll('.disc-item[data-filter]').forEach((item) => {
    item.addEventListener('click', () => {
      const cat = item.getAttribute('data-filter');
      document.querySelectorAll('#publicEventsList .event-row').forEach((row) => {
        if (cat === 'all' || row.getAttribute('data-category') === cat) {
          row.style.display = 'flex';
        } else {
          row.style.display = 'none';
        }
      });
    });
  });

  document.getElementById('resetEventFilterLink')?.addEventListener('click', () => {
    document.querySelectorAll('#publicEventsList .event-row').forEach((row) => {
      row.style.display = 'flex';
    });
  });

  // MODALE CANDIDATURA VOLONTARIO
  const volModal = document.getElementById('volunteerModal');
  const volTitle = document.getElementById('volModalTitle');
  const volSubtitle = document.getElementById('volModalSubtitle');
  const volEventInput = document.getElementById('volEventTitle');
  const volForm = document.getElementById('volunteerApplicationForm');
  const volFeedback = document.getElementById('volFormFeedback');

  function openVolunteerModal(eventName, eventMeta) {
    if (volTitle) volTitle.textContent = eventName ? `Candidatura: ${eventName}` : 'Disponibilità Volontario';
    if (volSubtitle) volSubtitle.textContent = eventMeta || 'Compila i dati essenziali per entrare nella rete volontari MiCo.';
    if (volEventInput) volEventInput.value = eventName || 'Disponibilità generale';
    if (volFeedback) { volFeedback.textContent = ''; volFeedback.className = 'form-feedback'; }
    volModal?.classList.add('open');
  }

  document.addEventListener('click', (e) => {
    const btn = e.target.closest('.btn-event-apply');
    if (btn) {
      const name = btn.getAttribute('data-event') || 'Evento sportivo';
      const date = btn.getAttribute('data-date') || '';
      const place = btn.getAttribute('data-place') || '';
      openVolunteerModal(name, `${date}${place ? ' · ' + place : ''}`);
    }
  });

  document.getElementById('openGeneralVolunteerModal')?.addEventListener('click', () => {
    openVolunteerModal('Disponibilità generale community', 'Manifestazione di interesse per i prossimi eventi sportivi.');
  });

  document.getElementById('closeVolunteerModal')?.addEventListener('click', () => volModal?.classList.remove('open'));
  volModal?.addEventListener('click', (e) => { if (e.target === volModal) volModal.classList.remove('open'); });

  volForm?.addEventListener('submit', async (e) => {
    e.preventDefault();
    if (!volFeedback) return;
    if (!sb) {
      volFeedback.textContent = 'Archivio non ancora collegato: configura SUPABASE_URL e SUPABASE_ANON_KEY in config.js per inviare realmente.';
      volFeedback.className = 'form-feedback error';
      return;
    }

    const payload = {
      event_title: volEventInput?.value || 'Disponibilità generale',
      full_name: document.getElementById('volFullName').value.trim(),
      email: document.getElementById('volEmail').value.trim(),
      phone: document.getElementById('volPhone').value.trim(),
      city: document.getElementById('volCity').value.trim(),
      privacy_accepted: document.getElementById('volPrivacyCheck').checked
    };

    const { error } = await sb.from('volunteer_applications').insert([payload]);
    if (error) {
      volFeedback.textContent = 'Errore durante l\'invio. Riprova più tardi.';
      volFeedback.className = 'form-feedback error';
    } else {
      volFeedback.textContent = 'Disponibilità registrata con successo! Grazie per il tuo supporto.';
      volFeedback.className = 'form-feedback success';
      volForm.reset();
    }
  });

  // MODALE RICHIESTA ORGANIZZAZIONI
  const orgModal = document.getElementById('orgModal');
  const orgForm = document.getElementById('orgRequestForm');
  const orgFeedback = document.getElementById('orgFormFeedback');

  document.getElementById('openOrgRequestModal')?.addEventListener('click', () => {
    if (orgFeedback) { orgFeedback.textContent = ''; orgFeedback.className = 'form-feedback'; }
    orgModal?.classList.add('open');
  });

  document.getElementById('closeOrgModal')?.addEventListener('click', () => orgModal?.classList.remove('open'));
  orgModal?.addEventListener('click', (e) => { if (e.target === orgModal) orgModal.classList.remove('open'); });

  orgForm?.addEventListener('submit', async (e) => {
    e.preventDefault();
    if (!orgFeedback) return;
    if (!sb) {
      orgFeedback.textContent = 'Archivio non ancora collegato: configura SUPABASE_URL e SUPABASE_ANON_KEY in config.js per inviare realmente.';
      orgFeedback.className = 'form-feedback error';
      return;
    }

    const payload = {
      organization_name: document.getElementById('orgName').value.trim(),
      contact_person: document.getElementById('orgContact').value.trim(),
      email: document.getElementById('orgEmail').value.trim(),
      event_name: document.getElementById('orgEventName').value.trim(),
      privacy_accepted: document.getElementById('orgPrivacyCheck').checked
    };

    const { error } = await sb.from('organization_requests').insert([payload]);
    if (error) {
      orgFeedback.textContent = 'Errore durante l\'invio della richiesta.';
      orgFeedback.className = 'form-feedback error';
    } else {
      orgFeedback.textContent = 'Richiesta inviata correttamente alla responsabile MiCo!';
      orgFeedback.className = 'form-feedback success';
      orgForm.reset();
    }
  });

  // MODALE DONAZIONI PAYPAL (ATTIVA SOLO SE PAYPAL_ME_HANDLE È CONFIGURATO IN CONFIG.JS)
  const donateModal = document.getElementById('donateModal');
  const amtButtons = document.querySelectorAll('.amt-btn');
  const customInput = document.getElementById('customDonationAmount');
  const donateContainer = document.getElementById('donateActionContainer');
  const donateNote = document.getElementById('donateConfigNote');
  const paypalHandle = (cfg.PAYPAL_ME_HANDLE || '').trim();

  function renderDonateButton(val) {
    const cleanVal = Math.max(1, parseInt(val, 10) || 5);
    if (!donateContainer) return;
    if (paypalHandle) {
      const url = `https://www.paypal.com/paypalme/${encodeURIComponent(paypalHandle)}/${cleanVal}`;
      donateContainer.innerHTML = `<a href="${url}" target="_blank" rel="noopener noreferrer" class="btn-paypal-active">Dona ${cleanVal} € con PayPal</a>`;
      if (donateNote) donateNote.textContent = 'Verrai reindirizzato alla pagina ufficiale PayPal.me del gruppo volontari.';
    } else {
      donateContainer.innerHTML = `<button type="button" class="btn-paypal-disabled" disabled aria-disabled="true">Donazione (${cleanVal} €) — Collegamento PayPal in attesa di verifica</button>`;
    }
  }

  renderDonateButton(5);

  [document.getElementById('openDonateModalNav'), document.getElementById('openDonateModalHero')].forEach((btn) => {
    btn?.addEventListener('click', () => donateModal?.classList.add('open'));
  });

  document.getElementById('closeDonateModal')?.addEventListener('click', () => donateModal?.classList.remove('open'));
  donateModal?.addEventListener('click', (e) => { if (e.target === donateModal) donateModal.classList.remove('open'); });

  amtButtons.forEach((btn) => {
    btn.addEventListener('click', () => {
      amtButtons.forEach((b) => b.classList.remove('active'));
      btn.classList.add('active');
      const amount = btn.getAttribute('data-amount') || '5';
      if (customInput) customInput.value = amount;
      renderDonateButton(amount);
    });
  });

  customInput?.addEventListener('input', () => {
    amtButtons.forEach((b) => b.classList.remove('active'));
    renderDonateButton(customInput.value);
  });

  function escapeHtml(str) {
    return String(str).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  }
});
