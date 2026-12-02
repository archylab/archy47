pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "../Common/SearchMatch.js" as SearchMatch

Singleton {
    id: root
    readonly property var log: Log.scoped("AppSearchService")

    property var applications: []
    property var _cachedVisibleApps: null
    property var _searchIndex: null
    property var _hiddenAppsSet: new Set()


    readonly property int maxResults: 10
    readonly property int frecencySampleSize: 10

    readonly property var timeBuckets: [
        {
            "maxDays": 4,
            "weight": 100
        },
        {
            "maxDays": 14,
            "weight": 70
        },
        {
            "maxDays": 31,
            "weight": 50
        },
        {
            "maxDays": 90,
            "weight": 30
        },
        {
            "maxDays": 99999,
            "weight": 10
        }
    ]

    function refreshApplications() {
        applications = DesktopEntries.applications.values;
        _cachedVisibleApps = null;
        _searchIndex = null;
    }

    function _rebuildHiddenSet() {
        _hiddenAppsSet = new Set(SessionData.hiddenApps || []);
        _cachedVisibleApps = null;
        _searchIndex = null;
    }

    function isAppHidden(app) {
        if (!app)
            return false;
        const appId = app.id || app.execString || app.exec || "";
        return _hiddenAppsSet.has(appId);
    }

    function _visibleSearchIndex() {
        if (_searchIndex !== null)
            return _searchIndex;
        const apps = getVisibleApplications();
        _searchIndex = {
            apps: apps,
            entries: apps.map(app => ({
                        app: app,
                        name: SearchMatch.prepareText(app.name),
                        genericName: (app.genericName || "").toLowerCase(),
                        comment: (app.comment || "").toLowerCase(),
                        id: (app.id || "").toLowerCase(),
                        keywords: app.keywords ? app.keywords.map(k => k.toLowerCase()) : []
                    }))
        };
        return _searchIndex;
    }

    function getVisibleApplications() {
        if (_cachedVisibleApps === null) {
            const seen = new Set();
            _cachedVisibleApps = applications.filter(app => {
                if (isAppHidden(app))
                    return false;
                const id = app.id;
                if (id && seen.has(id))
                    return false;
                if (id)
                    seen.add(id);
                return true;
            });
        }
        return _cachedVisibleApps.map(app => applyAppOverride(app));
    }

    Connections {
        target: SessionData
        function onHiddenAppsChanged() {
            root._rebuildHiddenSet();
        }
        function onAppOverridesChanged() {
            root._cachedVisibleApps = null;
            root._searchIndex = null;
        }
    }

    function applyAppOverride(app) {
        if (!app)
            return app;
        const appId = app.id || app.execString || app.exec || "";
        const override = SessionData.getAppOverride(appId);
        if (!override)
            return app;
        return Object.assign({}, app, {
            name: override.name || app.name,
            icon: override.icon || app.icon,
            comment: override.comment || app.comment,
            _override: override
        });
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root.refreshApplications();
        }
    }

    Component.onCompleted: {
        _rebuildHiddenSet();
        refreshApplications();
    }

    function calculateFrecency(app) {
        const usageRanking = AppUsageHistoryData.appUsageRanking || {};
        const appId = app.id || (app.execString || app.exec || "");
        const idVariants = [appId, appId.replace(".desktop", ""), app.id, app.id ? app.id.replace(".desktop", "") : null].filter(id => id);

        let usageData = null;
        for (const variant of idVariants) {
            if (usageRanking[variant]) {
                usageData = usageRanking[variant];
                break;
            }
        }

        if (!usageData || !usageData.usageCount) {
            return {
                "frecency": 0,
                "daysSinceUsed": 999999
            };
        }

        const usageCount = usageData.usageCount || 0;
        const lastUsed = usageData.lastUsed || 0;
        const now = Date.now();
        const daysSinceUsed = (now - lastUsed) / (1000 * 60 * 60 * 24);

        let timeBucketWeight = 10;
        for (const bucket of timeBuckets) {
            if (daysSinceUsed <= bucket.maxDays) {
                timeBucketWeight = bucket.weight;
                break;
            }
        }

        const contextBonus = 100;
        const sampleSize = Math.min(usageCount, frecencySampleSize);
        const frecency = (timeBucketWeight * contextBonus * sampleSize) / 100;

        return {
            "frecency": frecency,
            "daysSinceUsed": daysSinceUsed
        };
    }

    function searchApplications(query) {
        if (!query || query.length === 0)
            return getVisibleApplications();
        if (applications.length === 0)
            return [];

        const queryLower = query.toLowerCase().trim();
        const preparedQuery = SearchMatch.prepareQuery(queryLower);
        const scoredApps = [];
        const results = [];
        const index = _visibleSearchIndex();
        const visibleApps = index.apps;

        for (const entry of index.entries) {
            const textScore = scoreAppEntry(entry, queryLower, preparedQuery);
            if (textScore === 0)
                continue;
            const frecencyData = calculateFrecency(entry.app);
            results.push({
                "app": entry.app,
                "textScore": textScore,
                "frecency": frecencyData.frecency,
                "daysSinceUsed": frecencyData.daysSinceUsed
            });
        }

        for (const result of results) {
            const frecencyBonus = result.frecency > 0 ? Math.min(result.frecency, 2000) : 0;
            const recencyBonus = result.daysSinceUsed < 1 ? 1500 : result.daysSinceUsed < 7 ? 1000 : result.daysSinceUsed < 30 ? 500 : 0;

            const finalScore = result.textScore + frecencyBonus + recencyBonus;

            scoredApps.push({
                "app": result.app,
                "score": finalScore
            });
        }

        if (SessionData.searchAppActions) {
            const actionResults = searchAppActions(queryLower, visibleApps);
            for (const actionResult of actionResults) {
                scoredApps.push({
                    app: actionResult.app,
                    score: actionResult.score
                });
            }
        }

        scoredApps.sort((a, b) => b.score - a.score);
        return scoredApps.slice(0, maxResults).map(item => item.app);
    }

    function scoreAppEntry(entry, queryLower, preparedQuery) {
        const lexical = SearchMatch.lexicalScore(entry.name, preparedQuery);
        if (lexical > 0)
            return lexical;
        if (entry.genericName.startsWith(queryLower))
            return 800;
        if (entry.genericName.includes(queryLower))
            return 400;
        if (entry.id.includes(queryLower))
            return 350;
        for (const keyword of entry.keywords) {
            if (keyword.startsWith(queryLower))
                return 300;
            if (keyword.includes(queryLower))
                return 150;
        }
        if (entry.comment.includes(queryLower))
            return 50;
        return SearchMatch.fuzzyScore(entry.name, preparedQuery) || SearchMatch.typoScore(entry.name, preparedQuery);
    }

    function searchAppActions(query, apps) {
        const results = [];
        for (const app of apps) {
            if (!app.actions || app.actions.length === 0)
                continue;
            for (const action of app.actions) {
                const actionName = (action.name || "").toLowerCase();
                if (!actionName)
                    continue;

                let score = 0;
                if (actionName === query) {
                    score = 8000;
                } else if (actionName.startsWith(query)) {
                    score = 4000;
                } else if (actionName.includes(query)) {
                    score = 400;
                }

                if (score > 0) {
                    results.push({
                        app: {
                            name: action.name,
                            icon: action.icon || app.icon,
                            comment: app.name,
                            categories: app.categories || [],
                            isAction: true,
                            parentApp: app,
                            actionData: action
                        },
                        score: score
                    });
                }
            }
        }
        return results;
    }
}
