// ==UserScript==
// @name         YouTube Auto-Disable Subtitles
// @namespace    http://tampermonkey.net
// @version      5.0
// @description  Automatically turns off closed captions/subtitles once per video (including dynamically inserted & playlist embeds) with a short startup delay so they can still be re-enabled manually
// @match        *://*.youtube.com/*
// @match        *://*.youtube-nocookie.com/*
// @run-at       document-start
// @grant        none
// @downloadURL https://raw.githubusercontent.com/andis-sprinkis/nix-user-config/refs/heads/master/.local/share/userscripts/youtube_auto_disable_subtitles.user.js
// @updateURL   https://raw.githubusercontent.com/andis-sprinkis/nix-user-config/refs/heads/master/.local/share/userscripts/youtube_auto_disable_subtitles.user.js
/ ==/UserScript==

(function() {
    'use strict';

    let lastVideoId = null;
    let disabledForCurrentVideo = false;
    let delayTimer = null;

    function getCurrentVideoId() {
        // 1. Check the player's internal watch link (works reliably for playlist embeds & dynamic loads)
        const titleLink = document.querySelector('.ytp-title-link');
        if (titleLink && titleLink.href) {
            try {
                const linkUrl = new URL(titleLink.href);
                if (linkUrl.searchParams.has('v')) {
                    return linkUrl.searchParams.get('v');
                }
            } catch (e) {
                // Ignore malformed URLs during player initialization
            }
        }

        // 2. Fallback to current window URL parameters and paths
        const urlParams = new URLSearchParams(window.location.search);
        if (urlParams.has('v')) {
            return urlParams.get('v');
        }

        const pathParts = window.location.pathname.split('/');
        if (pathParts[1] === 'shorts' || pathParts[1] === 'live') {
            return pathParts[2] || null;
        }
        if (pathParts[1] === 'embed' && pathParts[2] && pathParts[2] !== 'videoseries') {
            return pathParts[2];
        }

        return null;
    }

    function attemptDisable() {
        if (disabledForCurrentVideo) return;

        const ccButton = document.querySelector('.ytp-subtitles-button');
        if (!ccButton) return;

        const pressedState = ccButton.getAttribute('aria-pressed');
        if (pressedState === 'true') {
            ccButton.click();
            disabledForCurrentVideo = true;
        } else if (pressedState === 'false') {
            // Subtitles are already off; mark handled so manual enabling isn't blocked
            disabledForCurrentVideo = true;
        }
    }

    function scheduleCheck() {
        const currentVideoId = getCurrentVideoId();
        if (!currentVideoId) return;

        // Reset state when navigating to a new video or advancing in an embedded playlist
        if (currentVideoId !== lastVideoId) {
            lastVideoId = currentVideoId;
            disabledForCurrentVideo = false;
            if (delayTimer) {
                clearTimeout(delayTimer);
                delayTimer = null;
            }
        }

        if (disabledForCurrentVideo) return;

        // Wait until the CC button actually exists in the DOM before starting the 600ms delay
        const ccButton = document.querySelector('.ytp-subtitles-button');
        if (!ccButton) return;

        if (!delayTimer) {
            delayTimer = setTimeout(() => {
                delayTimer = null;
                attemptDisable();
            }, 600);
        }
    }

    function initObserver() {
        const target = document.body || document.documentElement;
        if (!target) {
            window.addEventListener('DOMContentLoaded', initObserver, { once: true });
            return;
        }

        const observer = new MutationObserver(() => {
            scheduleCheck();
        });

        observer.observe(target, {
            childList: true,
            subtree: true,
            attributes: true,
            attributeFilter: ['href', 'aria-pressed']
        });

        // Also trigger when video playback actually begins (catches lazy-loaded or click-to-play embeds)
        document.addEventListener('playing', scheduleCheck, true);
        scheduleCheck();
    }

    window.addEventListener('yt-navigate-finish', () => {
        lastVideoId = null;
        disabledForCurrentVideo = false;
        if (delayTimer) {
            clearTimeout(delayTimer);
            delayTimer = null;
        }
        scheduleCheck();
    });

    initObserver();
})();
