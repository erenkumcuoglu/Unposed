package com.omegadijital.unposed

import android.app.Application
import com.omegadijital.unposed.app.AppModel

class UnposedApplication : Application() {
  lateinit var model: AppModel
    private set

  override fun onCreate() {
    super.onCreate()
    com.omegadijital.unposed.core.Analytics.start(this)
    com.omegadijital.unposed.core.Store.start(this)
    com.omegadijital.unposed.core.Push.start(this)
    com.omegadijital.unposed.core.AdMeasurement.init(this)
    model = AppModel(this)
    model.start()
  }
}
