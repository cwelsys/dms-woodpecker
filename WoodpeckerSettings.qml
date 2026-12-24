import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginSettings {
    pluginId: "woodpecker"

    StringSetting {
        settingKey: "serverUrl"
        label: "Server URL"
        placeholder: "https://ci.example.com"
    }

    StringSetting {
        settingKey: "tokenCommand"
        label: "Token Command"
        description: "A shell command that prints your personal access token. Only the command is stored, not the token."
        placeholder: "gopass show -o tokens/woodpecker"
    }

    ToggleSetting {
        settingKey: "showBird"
        label: "Woodpecker"
        description: "Show the pecking bird during a run. It always shows if everything below is off."
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showRepo"
        label: "Repo Name"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showStep"
        label: "Current Step"
        description: "The step running now, or the workflow when a pipeline has several"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showElapsed"
        label: "Elapsed Time"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showWhenIdle"
        label: "Show When Idle"
        description: "Keep the icon in the bar when nothing is running"
        defaultValue: false
    }
}
