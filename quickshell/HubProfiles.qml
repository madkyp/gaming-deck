import QtQuick
import QtQuick.Layouts

ColumnLayout {
    Layout.fillWidth:true
    property bool fxTab:hub.tab===2
    property var choices:hub.saved.filter(s=>fxTab?s.fx:s.launch)
    RowLayout {
        Layout.fillWidth:true
        Text {Layout.fillWidth:true;color:pal.text;font.pixelSize:15;font.bold:true;text:fxTab ? (hub.dataSet.preset || hub.tr("Sin preset","No preset")) : hub.tr("Perfiles de lanzamiento","Launch profiles");elide:Text.ElideRight}
        Chip {label:fxTab?hub.tr("Editar ↗","Edit ↗"):hub.tr("Crear perfil ↗","New profile ↗");active:true;on:!studioProc.running;onClicked:win.studio(fxTab?1:3)}
        Chip {label:hub.tr("Galería e intercambio ↗","Gallery & sharing ↗");onClicked:win.studio(0)}
    }
    RowLayout {
        visible:fxTab; Layout.fillWidth:true
        Image { visible:!!source.toString(); source:hub.path(hub.captures[0]); sourceSize.width:360; asynchronous:true; Layout.preferredWidth:180; Layout.preferredHeight:100;fillMode:Image.PreserveAspectFit }
        ColumnLayout {
            Layout.fillWidth:true
            Text { Layout.fillWidth:true;wrapMode:Text.Wrap;color:pal.dim;font.pixelSize:13
                text:[hub.dataSet.author,hub.dataSet.version || win.gp.fxMode,(hub.dataSet.chain||[]).length+" FX",hub.stats.find(s=>s.label===hub.dataSet.preset)?.avgFps ? hub.stats.find(s=>s.label===hub.dataSet.preset).avgFps+" FPS" : "",(hub.dataSet.issues||[]).length+" "+hub.tr("avisos","warnings")].filter(Boolean).join("   ·   ") }
            Text { Layout.fillWidth:true;wrapMode:Text.Wrap;color:pal.violet;font.pixelSize:12;text:(hub.dataSet.chain||[]).map(x=>x.split("@")[0]).join("  /  ") }
            Flow {
                Layout.fillWidth:true;spacing:5
                Chip {label:hub.tr("Comparar ↗","Compare ↗");onClicked:win.studio(2)}
                Chip {label:hub.tr("Diagnóstico ↗","Diagnostics ↗");onClicked:win.studio(4)}
                Chip {label:win.gp.pauseFx?hub.tr("Reanudar FX","Resume FX"):hub.tr("Pausar FX","Pause FX");on:!!win.gp.fx && !win.gameBusy && !gamePage.dirty;onClicked:win.runGame(["gprofile","set",win.selGame,"pauseFx="+(!win.gp.pauseFx)],win.t("SAVING…"))}
            }
        }
    }
    RowLayout {
        visible:!fxTab;Layout.fillWidth:true
        Connections { target: hub; function onFocusKeyChanged() { profileName.text="" } }
        Field {id:profileName;Layout.fillWidth:true;Layout.preferredHeight:34;placeholderText:hub.tr("Nombre para guardar, duplicar o renombrar","Name for save, duplicate or rename")}
        Chip {label:hub.tr("Guardar copia","Save copy");on:profileName.text.trim()!=="" && !win.gameBusy && !gamePage.dirty;onClicked:hub.change("capture",profileName.text.trim(),win.mods.applied?win.mods.profile||"":"")}
    }
    Repeater {
        model:choices
        delegate:Rectangle {
            required property var modelData
            Layout.fillWidth:true;implicitHeight:52;radius:9;color:pal.card;border.color:pal.border
            RowLayout {
                anchors.fill:parent;anchors.margins:9
                Text {Layout.fillWidth:true;elide:Text.ElideRight;color:pal.text;font.pixelSize:13;text:modelData.name+(modelData.mods?"   ·   "+modelData.mods:"")}
                Chip {visible:!fxTab;label:hub.tr("Renombrar","Rename");on:!!profileName.text.trim() && !win.gameBusy;onClicked:hub.change("rename",modelData.id,profileName.text.trim())}
                Chip {visible:!fxTab;label:hub.tr("Duplicar","Duplicate");on:!!profileName.text.trim() && !win.gameBusy;onClicked:hub.change("duplicate",modelData.id,profileName.text.trim())}
                Chip {visible:!fxTab;label:"▶ "+hub.tr("Solo parámetros","Launch only");on:!win.gameBusy && !win.selUpdate;onClicked:gamePage.temporary("profile",modelData.id)}
                Chip {label:fxTab?hub.tr("Aplicar FX","Apply FX"):hub.tr("Aplicar todo","Apply all");active:true;on:!win.gameBusy && !gamePage.dirty;onClicked:hub.check(label+" · "+modelData.name,()=>hub.change(fxTab?"look":"apply",modelData.id))}
            }
        }
    }
    Text {visible:choices.length===0;Layout.fillWidth:true;color:pal.dim;font.pixelSize:12;text:hub.tr("Guarda un perfil en FX Studio para acceder a él aquí.","Save a profile in FX Studio to see it here.")}
}
