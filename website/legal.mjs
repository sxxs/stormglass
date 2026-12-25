// Adapted from the owner's site flipschach.de. Marks [OFFEN: …] must be gone before the site goes online. No legal advice.
const mail = 'mailbox-stormglass@mailbox.org';
const address = 'Dominik Herrmann<br>St.-Peter-Str. 19<br>86529 Schrobenhausen';
export const legal = {
  'impressum.html': { title: 'Impressum', html: `<h1>Impressum</h1>
<h2>Angaben gemäß § 5 des Digitale-Dienste-Gesetzes (DDG)</h2><p>${address}</p>
<h2>Kontakt</h2><p>E-Mail: <a href="mailto:${mail}">${mail}</a><br>Telefon: 08252 889255</p>
<h2>Verbraucherstreitbeilegung</h2><p>Ich bin nicht bereit und nicht verpflichtet, an Streitbeilegungsverfahren vor einer Verbraucherschlichtungsstelle teilzunehmen.</p>
<h2>Schrift</h2><p>Die Schrift Jost steht unter der <a href="fonts/OFL-Jost.txt">SIL Open Font License 1.1</a>.</p>
<section id="english" lang="en"><h1>Legal notice</h1>
<h2>Information under Section 5 of the German Digital Services Act (DDG)</h2><p>${address}<br>Germany</p>
<h2>Contact</h2><p>Email: <a href="mailto:${mail}">${mail}</a><br>Phone: +49 8252 889255</p>
<h2>Consumer dispute resolution</h2><p>I am neither willing nor obliged to take part in dispute resolution proceedings before a consumer arbitration board.</p>
<h2>Font</h2><p>The font Jost is licensed under the <a href="fonts/OFL-Jost.txt">SIL Open Font License 1.1</a>.</p></section>` },
  'datenschutz.html': { title: 'Datenschutz', html: `<h1>Datenschutz</h1>
<h2>Kurz gesagt</h2><p>Diese Website setzt keine Cookies, speichert nichts in deinem Browser und bindet nichts von anderen Servern ein. Was du in die Namenssuche tippst, bleibt in deinem Browser. Die App Stormglass fragt alle 7 Tage bei dieser Website nach einer neuen Version. Das lässt sich abschalten. Sonst baut sie keine Netzwerkverbindungen auf.</p>
<h2>Verantwortlich</h2><p>${address}<br>E-Mail: <a href="mailto:${mail}">${mail}</a></p>
<h2>Hosting und Server-Protokolle</h2><p>Die Website liegt auf einem virtuellen Server, den ich bei der Hetzner Online GmbH, Industriestr. 25, 91710 Gunzenhausen, miete. Er steht in einem Rechenzentrum in Falkenstein. Beim Aufruf braucht der Server deine IP-Adresse, um die Antwort zurückzuschicken; er speichert sie nicht.</p>
<p>Das gilt auch, wenn die App nach einer neuen Version fragt oder sie mit deinem Einverständnis lädt. Die Anfrage enthält nur den Namen Stormglass, keine Angaben zu dir, deinem Mac oder deiner Nutzung. Abschalten kannst du sie in den Einstellungen der App.</p>
<p>Zu jeder Anfrage protokolliert der Server Datum und Uhrzeit, die aufgerufene Adresse, den Statuscode und die übertragene Datenmenge, aber keine IP-Adresse, keine Angaben zu Browser oder Betriebssystem und keine zuvor besuchte Seite. Die Protokolle helfen mir, Fehler zu finden und Angriffe abzuwehren. Nach 14 Tagen werden sie gelöscht.</p>
<p>Rechtsgrundlage ist Art. 6 Abs. 1 lit. f DSGVO. Das berechtigte Interesse ist eine sichere und funktionierende Website. Hetzner betreibt die Technik des Servers als Auftragsverarbeiter (Art. 28 DSGVO); ein Vertrag dazu liegt vor.</p>
<h2>E-Mail</h2><p>Wenn du mir schreibst, verwende ich deine Adresse und deine Nachricht nur, um zu antworten, und lösche sie, wenn die Sache erledigt ist.</p>
<h2>Deine Rechte</h2><p>Du hast das Recht auf Auskunft, Berichtigung, Löschung, Einschränkung der Verarbeitung, Datenübertragbarkeit und Widerspruch (Art. 15 bis 21 DSGVO). Du kannst dich außerdem bei einer Aufsichtsbehörde beschweren, zum Beispiel beim Bayerischen Landesamt für Datenschutzaufsicht (BayLDA), Promenade 18, 91522 Ansbach.</p>
<section id="english" lang="en"><h1>Privacy</h1>
<h2>In short</h2><p>This website sets no cookies, stores nothing in your browser and loads nothing from other servers. What you type into the name search stays in your browser. The Stormglass app asks this website for a new version every 7 days. You can turn that off. It makes no other network connections.</p>
<h2>Controller</h2><p>${address}, Germany<br>Email: <a href="mailto:${mail}">${mail}</a></p>
<h2>Hosting and server logs</h2><p>The website runs on a virtual server that I rent from Hetzner Online GmbH, Industriestr. 25, 91710 Gunzenhausen, Germany. It is in a data center in Falkenstein, Germany. When you open a page, the server needs your IP address to send the answer back; it does not store it.</p>
<p>The same applies when the app asks for a new version, or downloads it with your consent. The request contains only the name Stormglass and nothing about you, your Mac or how you use it. You can turn it off in the settings of the app.</p>
<p>For each request the server logs date and time, the address requested, the status code and the amount of data, but no IP address, no browser or operating system and no referring page. The logs help me find errors and fend off attacks. They are deleted after 14 days.</p>
<p>The legal basis is Art. 6(1)(f) GDPR. The legitimate interest is a secure, working website. Hetzner runs the server’s technology as a processor (Art. 28 GDPR); an agreement is in place.</p>
<h2>Email</h2><p>If you write to me, I use your address and message only to reply, and delete them once the matter is settled.</p>
<h2>Your rights</h2><p>You have the right of access, rectification, erasure, restriction of processing, data portability and objection (Art. 15 to 21 GDPR). You may also complain to a supervisory authority, for example the Bavarian State Office for Data Protection Supervision (BayLDA), Promenade 18, 91522 Ansbach, Germany.</p></section>` },
};
