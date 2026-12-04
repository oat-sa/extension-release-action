<?php

// === inputs for github action =============
$currentBranchName = 'release-1111.2222.3333';
$deps = 'oat-sa/extension-tao-item=13.7.3.4, oat-sa/tao-core=56.13.1.6';  // for taoQtiItem; if there are related PRs which update extensions it relies on for js/css
$communityVersion = '2026.10.7';
// ========  end inputs for github action ========

$communityUrl = 'https://raw.githubusercontent.com/oat-sa/tao-community/refs/tags/' . $communityVersion . '/composer.json';
$communityComposerContent = file_get_contents($communityUrl);
if ($communityComposerContent === false) {
    die("Error: Unable to download the tao-community composer.");
}

parse_str(str_replace(',', '&', $deps), $depsStr);
$depsArray = json_decode(json_encode($depsStr), true);

$composerArray = json_decode(file_get_contents('./composer.json'), true);
$communityComposerArray = json_decode($communityComposerContent, true);

// ========  prepare composer require ========

// 1. fix all dependenices to specific version from tao-community
foreach ($composerArray["require"] as $ownDepKey => $ownDepVersion) {
    if (isset($communityComposerArray["require"][$ownDepKey])) {
        $composerArray["require"][$ownDepKey] = $communityComposerArray["require"][$ownDepKey];
    }
}
// 2. explicitly requested dependencies (only tags for now, or use full syntax 'dev-my/branch/name as 44.55.66')
foreach ($depsArray as $depKey => $depValue) {
    $composerArray["require"][$depKey] = $depValue;
}
// 3. self
$packageName = $composerArray["name"];
$composerArray["require"][$packageName] = 'dev-' . $currentBranchName . ' as v' . $communityComposerArray["require"][$packageName];

// ========  end prepare composer require ========

$composerArray["repositories"] = array_key_exists("repositories", $composerArray) ? $composerArray["repositories"] : [];
$composerArray["repositories"][] = [
    "type" => "vcs",
    "url" => "https://github.com/" . $composerArray["name"] . ".git"
];

$composerArray['config'] = $composerArray['config'] ?? [];
$composerArray['config']['allow-plugins'] = $composerArray['config']['allow-plugins'] ?? [];
$composerArray['config']['allow-plugins']['oat-sa/*'] = true;

unset($composerArray['name']);
file_put_contents('./composer-release.json', json_encode($composerArray, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES));

echo 'Composer file successfully generated: ' . PHP_EOL . file_get_contents('./composer-release.json');
