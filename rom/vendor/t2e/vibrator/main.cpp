/*
 * Copyright (C) 2019 The Android Open Source Project
 * Copyright (C) 2026 The Type10 OS authors
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#define LOG_TAG "t2e-vibrator"

#include <android/binder_manager.h>
#include <android/binder_process.h>
#include <log/log.h>
#include <stdlib.h>
#include <unistd.h>

#include "Vibrator.h"

// Any exit makes init start the vendor's service (t2e-vibrator.rc).
int main() {
    // system_server waits for this service at boot, so do not hang here.
    alarm(5);

    auto vibrator = ndk::SharedRefBase::make<t2e::Vibrator>();
    if (!vibrator->usable()) return EXIT_FAILURE;
    auto manager = ndk::SharedRefBase::make<t2e::VibratorManager>(vibrator);

    ABinderProcess_setThreadPoolMaxThreadCount(0);
    const auto add = [](const ndk::SpAIBinder& binder, const char* descriptor) {
        const std::string name = std::string(descriptor) + "/default";
        const auto status = AServiceManager_addService(binder.get(), name.c_str());
        if (status != STATUS_OK) ALOGE("cannot register %s: %d", name.c_str(), status);
        return status == STATUS_OK;
    };
    // The manager last: Android asks for it first.
    if (!add(vibrator->asBinder(), t2e::Vibrator::descriptor) ||
        !add(manager->asBinder(), t2e::VibratorManager::descriptor)) {
        return EXIT_FAILURE;
    }
    alarm(0);
    ALOGI("ready");
    ABinderProcess_joinThreadPool();
    return EXIT_FAILURE;
}
