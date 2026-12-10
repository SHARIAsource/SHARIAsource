// The vendored plupload widget (vendor/assets/javascripts/plupload-2.3.1)
// is written for the jQuery UI 1.11 button API: buttonset(), the icons
// and text options, and button() on a radio input. jQuery UI 1.14 still
// has that API, but defines it only when this flag is true at the time
// jQuery UI loads. So admin.js requires this file before jquery-ui.
// ponytail: this lasts while jQuery UI ships the 1.11 API. When a release
// drops it, change the widget to icon, showLabel, checkboxradio() and
// controlgroup(). See #132.
jQuery.uiBackCompat = true;
