/*
 * Copyright (C) 2019 The Android Open Source Project
 * Copyright (C) 2026 The Type10 OS authors
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#define LOG_TAG "t2e-vibrator"

#include "Vibrator.h"

#include <errno.h>
#include <fcntl.h>
#include <log/log.h>
#include <string.h>
#include <unistd.h>

#include <utility>

namespace t2e {

namespace {

constexpr int32_t kVibratorId = 1;

constexpr const char* kState = "state";
constexpr const char* kDuration = "duration";
constexpr const char* kActivate = "activate";

// Milliseconds, as the vendor's service.
constexpr std::pair<Effect, int32_t> kEffects[] = {
        {Effect::CLICK, 30},       {Effect::DOUBLE_CLICK, 70}, {Effect::TICK, 50},
        {Effect::HEAVY_CLICK, 90}, {Effect::TEXTURE_TICK, 50},
};

ScopedAStatus unsupported() {
    return ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
}

}  // namespace

bool Vibrator::usable() const {
    for (const char* node : {kState, kDuration, kActivate}) {
        const std::string path = mDir + "/" + node;
        if (access(path.c_str(), W_OK) != 0) {
            ALOGE("%s: %s", path.c_str(), strerror(errno));
            return false;
        }
    }
    return true;
}

bool Vibrator::write(const char* node, int32_t value) const {
    const std::string path = mDir + "/" + node, text = std::to_string(value);
    const int fd = open(path.c_str(), O_WRONLY | O_CLOEXEC);
    const bool ok = fd >= 0 && ::write(fd, text.data(), text.size()) == ssize_t(text.size());
    if (!ok) ALOGE("%s = %d: %s", path.c_str(), value, strerror(errno));
    if (fd >= 0) close(fd);
    return ok;
}

ScopedAStatus Vibrator::getCapabilities(int32_t* _aidl_return) {
    *_aidl_return = 0;
    return ScopedAStatus::ok();
}

ScopedAStatus Vibrator::off() {
    std::lock_guard lock(mMutex);
    return write(kActivate, 0) ? ScopedAStatus::ok()
                               : ScopedAStatus::fromExceptionCode(EX_SERVICE_SPECIFIC);
}

ScopedAStatus Vibrator::on(int32_t timeoutMs, const Callback& callback) {
    if (callback) return unsupported();
    if (timeoutMs <= 0) return ScopedAStatus::fromExceptionCode(EX_ILLEGAL_ARGUMENT);
    std::lock_guard lock(mMutex);
    // The trigger ignores "activate" while its timer runs, so stop that first.
    const bool ok = write(kActivate, 0) && write(kState, 1) && write(kDuration, timeoutMs) &&
                    write(kActivate, 1);
    return ok ? ScopedAStatus::ok() : ScopedAStatus::fromExceptionCode(EX_SERVICE_SPECIFIC);
}

ScopedAStatus Vibrator::perform(Effect effect, EffectStrength strength, const Callback& callback,
                                int32_t* _aidl_return) {
    if (strength < EffectStrength::LIGHT || strength > EffectStrength::STRONG) return unsupported();
    for (const auto& [supported, ms] : kEffects) {
        if (supported != effect) continue;
        *_aidl_return = ms;
        return on(ms, callback);
    }
    return unsupported();
}

ScopedAStatus Vibrator::getSupportedEffects(std::vector<Effect>* _aidl_return) {
    for (const auto& [effect, ms] : kEffects) _aidl_return->push_back(effect);
    return ScopedAStatus::ok();
}

// Not possible with this motor, and not among the capabilities.
ScopedAStatus Vibrator::setAmplitude(float) { return unsupported(); }
ScopedAStatus Vibrator::setExternalControl(bool) { return unsupported(); }
ScopedAStatus Vibrator::getCompositionDelayMax(int32_t*) { return unsupported(); }
ScopedAStatus Vibrator::getCompositionSizeMax(int32_t*) { return unsupported(); }
ScopedAStatus Vibrator::getSupportedPrimitives(std::vector<CompositePrimitive>*) { return unsupported(); }
ScopedAStatus Vibrator::getPrimitiveDuration(CompositePrimitive, int32_t*) { return unsupported(); }
ScopedAStatus Vibrator::compose(const std::vector<CompositeEffect>&, const Callback&) { return unsupported(); }
ScopedAStatus Vibrator::getSupportedAlwaysOnEffects(std::vector<Effect>*) { return unsupported(); }
ScopedAStatus Vibrator::alwaysOnEnable(int32_t, Effect, EffectStrength) { return unsupported(); }
ScopedAStatus Vibrator::alwaysOnDisable(int32_t) { return unsupported(); }
ScopedAStatus Vibrator::getResonantFrequency(float*) { return unsupported(); }
ScopedAStatus Vibrator::getQFactor(float*) { return unsupported(); }
ScopedAStatus Vibrator::getFrequencyResolution(float*) { return unsupported(); }
ScopedAStatus Vibrator::getFrequencyMinimum(float*) { return unsupported(); }
ScopedAStatus Vibrator::getBandwidthAmplitudeMap(std::vector<float>*) { return unsupported(); }
ScopedAStatus Vibrator::getPwlePrimitiveDurationMax(int32_t*) { return unsupported(); }
ScopedAStatus Vibrator::getPwleCompositionSizeMax(int32_t*) { return unsupported(); }
ScopedAStatus Vibrator::getSupportedBraking(std::vector<Braking>*) { return unsupported(); }
ScopedAStatus Vibrator::composePwle(const std::vector<PrimitivePwle>&, const Callback&) { return unsupported(); }

ScopedAStatus VibratorManager::getCapabilities(int32_t* _aidl_return) {
    *_aidl_return = 0;
    return ScopedAStatus::ok();
}

ScopedAStatus VibratorManager::getVibratorIds(std::vector<int32_t>* _aidl_return) {
    *_aidl_return = {kVibratorId};
    return ScopedAStatus::ok();
}

ScopedAStatus VibratorManager::getVibrator(int32_t id, std::shared_ptr<IVibrator>* _aidl_return) {
    if (id != kVibratorId) return ScopedAStatus::fromExceptionCode(EX_ILLEGAL_ARGUMENT);
    *_aidl_return = mVibrator;
    return ScopedAStatus::ok();
}

ScopedAStatus VibratorManager::prepareSynced(const std::vector<int32_t>&) { return unsupported(); }
ScopedAStatus VibratorManager::triggerSynced(const Callback&) { return unsupported(); }
ScopedAStatus VibratorManager::cancelSynced() { return unsupported(); }

}  // namespace t2e
