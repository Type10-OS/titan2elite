/*
 * Copyright (C) 2019 The Android Open Source Project
 * Copyright (C) 2026 The Type10 OS authors
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#pragma once

#include <aidl/android/hardware/vibrator/BnVibrator.h>
#include <aidl/android/hardware/vibrator/BnVibratorManager.h>

#include <memory>
#include <mutex>
#include <string>
#include <utility>
#include <vector>

namespace t2e {

using namespace aidl::android::hardware::vibrator;
using Callback = std::shared_ptr<IVibratorCallback>;
using ndk::ScopedAStatus;

// A motor behind the kernel's "transient" LED trigger: on for a number of
// milliseconds, no strength control. The kernel turns it off by itself.
//
// Android reads vibrator ID, capabilities and effects once per start, so they are
// those of the vendor's service, which can take over at any time. It has no
// capabilities and rejects callbacks; Android then times vibrations itself.
class Vibrator : public BnVibrator {
  public:
    explicit Vibrator(std::string dir = "/sys/class/leds/vibrator") : mDir(std::move(dir)) {}

    // Whether all nodes exist and are writable.
    bool usable() const;

    ScopedAStatus getCapabilities(int32_t* _aidl_return) override;
    ScopedAStatus off() override;
    ScopedAStatus on(int32_t timeoutMs, const Callback& callback) override;
    ScopedAStatus perform(Effect effect, EffectStrength strength, const Callback& callback,
                          int32_t* _aidl_return) override;
    ScopedAStatus getSupportedEffects(std::vector<Effect>* _aidl_return) override;

    ScopedAStatus setAmplitude(float) override;
    ScopedAStatus setExternalControl(bool) override;
    ScopedAStatus getCompositionDelayMax(int32_t*) override;
    ScopedAStatus getCompositionSizeMax(int32_t*) override;
    ScopedAStatus getSupportedPrimitives(std::vector<CompositePrimitive>*) override;
    ScopedAStatus getPrimitiveDuration(CompositePrimitive, int32_t*) override;
    ScopedAStatus compose(const std::vector<CompositeEffect>&, const Callback&) override;
    ScopedAStatus getSupportedAlwaysOnEffects(std::vector<Effect>*) override;
    ScopedAStatus alwaysOnEnable(int32_t, Effect, EffectStrength) override;
    ScopedAStatus alwaysOnDisable(int32_t) override;
    ScopedAStatus getResonantFrequency(float*) override;
    ScopedAStatus getQFactor(float*) override;
    ScopedAStatus getFrequencyResolution(float*) override;
    ScopedAStatus getFrequencyMinimum(float*) override;
    ScopedAStatus getBandwidthAmplitudeMap(std::vector<float>*) override;
    ScopedAStatus getPwlePrimitiveDurationMax(int32_t*) override;
    ScopedAStatus getPwleCompositionSizeMax(int32_t*) override;
    ScopedAStatus getSupportedBraking(std::vector<Braking>*) override;
    ScopedAStatus composePwle(const std::vector<PrimitivePwle>&, const Callback&) override;

  private:
    bool write(const char* node, int32_t value) const;

    const std::string mDir;
    std::mutex mMutex;
};

class VibratorManager : public BnVibratorManager {
  public:
    explicit VibratorManager(std::shared_ptr<IVibrator> vibrator) : mVibrator(std::move(vibrator)) {}

    ScopedAStatus getCapabilities(int32_t* _aidl_return) override;
    ScopedAStatus getVibratorIds(std::vector<int32_t>* _aidl_return) override;
    ScopedAStatus getVibrator(int32_t id, std::shared_ptr<IVibrator>* _aidl_return) override;
    ScopedAStatus prepareSynced(const std::vector<int32_t>&) override;
    ScopedAStatus triggerSynced(const Callback&) override;
    ScopedAStatus cancelSynced() override;

  private:
    const std::shared_ptr<IVibrator> mVibrator;
};

}  // namespace t2e
