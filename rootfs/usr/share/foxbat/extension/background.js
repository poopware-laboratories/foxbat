// Starting a Linux app visits a page on this computer; that isn't browsing.
chrome.history.onVisited.addListener(item => {
  if (/^http:\/\/127\.0\.0\.1:702[57]\//.test(item.url)) setTimeout(() => chrome.history.deleteUrl({url: item.url}), 10000);      // Chrome forgets a page's icon with it, and the launcher may need that
});
