package com.omegadijital.unposed

import android.app.Application
import com.omegadijital.unposed.app.AppModel

class UnposedApplication : Application() {
  lateinit var model: AppModel
    private set

  override fun onCreate() {
    super.onCreate()
    model = AppModel(this)
    model.start()
  }
}
