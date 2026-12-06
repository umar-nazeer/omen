"""Generate a dependency-free Xcode project using deterministic object identifiers.

Targets: the app, one Safari content blocker per rule slot (baseline parts plus personal rules),
the Screen Time monitor extension and the unit tests. Run again after adding or removing Swift files.
"""
from pathlib import Path
import hashlib, json, plistlib, sys

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
from prepare_data import SHARDS, PERSONAL, slots

def ident(name): return hashlib.sha1(name.encode()).hexdigest()[:24].upper()
def q(value): return json.dumps(str(value),ensure_ascii=False)
def array(items): return '('+','.join(items)+',)' if items else '()'
objects={}
def obj(key,body):
    identifier=ident(key);objects[identifier]=body;return identifier
def settings(values): return '{'+''.join(q(k)+' = '+q(v)+';' for k,v in values.items())+'}'
def plist(path, value):
    path=ROOT/path;path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(plistlib.dumps(value,sort_keys=False))

def suffix(slot): return 'Personal' if slot==PERSONAL else slot
def blocker(slot): return 'OmenBlocker'+suffix(slot)
# iOS setzt den App-Namen selbst davor («Poleward — Casino Blocker»).
BLOCKER_TITLES={'1':'Porn Blocker 1','2':'Porn Blocker 2','3':'Casino Blocker',PERSONAL:'Word Filter'}
def blocker_title(slot): return BLOCKER_TITLES.get(slot,'Blocker '+slot)

APP='com.apple.product-type.application'; EXT='com.apple.product-type.app-extension'; TEST='com.apple.product-type.bundle.unit-test'

def swift(*folders):
    return sorted({p.relative_to(ROOT).as_posix() for folder in folders for p in (ROOT/folder).rglob('*.swift')})

def main():
    project=ROOT/'Omen.xcodeproj';(project/'xcshareddata/xcschemes').mkdir(parents=True,exist_ok=True)
    common={'CFBundleDevelopmentRegion':'en','CFBundleExecutable':'$(EXECUTABLE_NAME)','CFBundleIdentifier':'$(PRODUCT_BUNDLE_IDENTIFIER)',
            'CFBundleInfoDictionaryVersion':'6.0','CFBundleName':'$(PRODUCT_NAME)','CFBundleShortVersionString':'1.2','CFBundleVersion':'$(OMEN_BUILD)',
            'OmenAppGroup':'$(APP_GROUP_IDENTIFIER)'}
    plist(Path('Omen/Info.plist'),common|{'CFBundleName':'Poleward','CFBundleDisplayName':'Poleward','ITSAppUsesNonExemptEncryption':False,'CFBundlePackageType':'APPL','LSRequiresIPhoneOS':True,
        'UILaunchScreen':{},'UISupportedInterfaceOrientations':['UIInterfaceOrientationPortrait'],
        'OmenBlockerPrefix':'$(OMEN_BUNDLE_ID).Blocker','OmenBaselineShards':str(SHARDS),
        'OmenRefreshTaskID':'$(OMEN_BUNDLE_ID).refresh','BGTaskSchedulerPermittedIdentifiers':['$(OMEN_BUNDLE_ID).refresh'],
        'UIBackgroundModes':['fetch'],'UIApplicationSceneManifest':{'UIApplicationSupportsMultipleScenes':False}})
    # One Info.plist for every content blocker; slot and display name come from build settings.
    plist(Path('ContentBlocker/Info.plist'),common|{'CFBundleDisplayName':'$(OMEN_BLOCKER_DISPLAY_NAME)','CFBundlePackageType':'XPC!',
        'OmenRuleSlot':'$(OMEN_RULE_SLOT)',
        'NSExtension':{'NSExtensionPointIdentifier':'com.apple.Safari.content-blocker','NSExtensionPrincipalClass':'$(PRODUCT_MODULE_NAME).ContentBlockerRequestHandler'}})
    plist(Path('ActivityMonitor/Info.plist'),common|{'CFBundleDisplayName':'Poleward Release Monitor','CFBundlePackageType':'XPC!',
        'NSExtension':{'NSExtensionPointIdentifier':'com.apple.deviceactivity.monitor-extension','NSExtensionPrincipalClass':'$(PRODUCT_MODULE_NAME).OmenActivityMonitor'}})
    groups=['$(APP_GROUP_IDENTIFIER)']
    plist(Path('Omen/Omen.entitlements'),{'com.apple.developer.family-controls':True,'com.apple.security.application-groups':groups})
    plist(Path('ContentBlocker/ContentBlocker.entitlements'),{'com.apple.security.application-groups':groups})
    plist(Path('ActivityMonitor/ActivityMonitor.entitlements'),{'com.apple.developer.family-controls':True,'com.apple.security.application-groups':groups})
    plist(Path('Omen/Resources/PrivacyInfo.xcprivacy'),{'NSPrivacyTracking':False,'NSPrivacyTrackingDomains':[],
        'NSPrivacyCollectedDataTypes':[],'NSPrivacyAccessedAPITypes':[{'NSPrivacyAccessedAPIType':'NSPrivacyAccessedAPICategoryFileTimestamp','NSPrivacyAccessedAPITypeReasons':['C617.1']},{'NSPrivacyAccessedAPIType':'NSPrivacyAccessedAPICategoryUserDefaults','NSPrivacyAccessedAPITypeReasons':['CA92.1']}]})
    assets=ROOT/'Omen/Resources/Assets.xcassets';(assets/'AppIcon.appiconset').mkdir(parents=True,exist_ok=True)
    info={'author':'xcode','version':1}
    (assets/'Contents.json').write_text(json.dumps({'info':info}))
    # The logo inside the app is drawn in SwiftUI (Omen/UI/PolewardLogo.swift); the icon comes from tools/make_app_icon.py.
    (assets/'AppIcon.appiconset/Contents.json').write_text(json.dumps({'images':[{'filename':'icon-1024.png','idiom':'universal','platform':'ios','size':'1024x1024'}],'info':info}))

    refs={}; rootchildren=[]
    def file(path,kind):
        if path in refs:return refs[path]
        r=obj('file:'+path,'isa = PBXFileReference; lastKnownFileType = '+kind+'; path = '+q(path)+'; sourceTree = "<group>";')
        refs[path]=r;rootchildren.append(r);return r
    config=file('Configuration.xcconfig','text.xcconfig')
    for path in ['Omen/Info.plist','Omen/Omen.entitlements','ContentBlocker/Info.plist','ContentBlocker/ContentBlocker.entitlements',
                 'ActivityMonitor/Info.plist','ActivityMonitor/ActivityMonitor.entitlements']:file(path,'text.plist.xml')

    extension_runpath='$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks'
    specs=[{'name':'Omen','type':APP,'product':'Omen.app','sources':swift('Omen','Shared'),
            'resources':['Omen/Resources/Assets.xcassets','Omen/Resources/Data','Omen/Resources/PrivacyInfo.xcprivacy'],
            'settings':{'PRODUCT_BUNDLE_IDENTIFIER':'$(OMEN_BUNDLE_ID)','INFOPLIST_FILE':'Omen/Info.plist','CODE_SIGN_ENTITLEMENTS':'Omen/Omen.entitlements',
                        'ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon'}}]
    for slot in slots():
        specs.append({'name':blocker(slot),'type':EXT,'product':blocker(slot)+'.appex','sources':swift('ContentBlocker'),
            'resources':[f'ContentBlocker/rules-{slot}.json'],
            'settings':{'PRODUCT_BUNDLE_IDENTIFIER':'$(OMEN_BUNDLE_ID).Blocker'+suffix(slot),'INFOPLIST_FILE':'ContentBlocker/Info.plist',
                        'CODE_SIGN_ENTITLEMENTS':'ContentBlocker/ContentBlocker.entitlements','APPLICATION_EXTENSION_API_ONLY':'YES','SKIP_INSTALL':'YES',
                        'LD_RUNPATH_SEARCH_PATHS':extension_runpath,'OMEN_RULE_SLOT':slot,'OMEN_BLOCKER_DISPLAY_NAME':blocker_title(slot)}})
    specs.append({'name':'OmenMonitor','type':EXT,'product':'OmenMonitor.appex','sources':swift('ActivityMonitor','Shared'),'resources':[],
        'settings':{'PRODUCT_BUNDLE_IDENTIFIER':'$(OMEN_BUNDLE_ID).Monitor','INFOPLIST_FILE':'ActivityMonitor/Info.plist',
                    'CODE_SIGN_ENTITLEMENTS':'ActivityMonitor/ActivityMonitor.entitlements','APPLICATION_EXTENSION_API_ONLY':'YES','SKIP_INSTALL':'YES',
                    'LD_RUNPATH_SEARCH_PATHS':extension_runpath}})
    specs.append({'name':'OmenTests','type':TEST,'product':'OmenTests.xctest','sources':swift('Tests/iOS','Tests/Core'),'resources':[],
        'settings':{'PRODUCT_BUNDLE_IDENTIFIER':'$(OMEN_BUNDLE_ID).Tests','GENERATE_INFOPLIST_FILE':'YES','TEST_HOST':'$(BUILT_PRODUCTS_DIR)/Omen.app/Omen','BUNDLE_LOADER':'$(TEST_HOST)'}})
    extensions=[s['name'] for s in specs if s['type']==EXT]
    targetids={s['name']:ident('target:'+s['name']) for s in specs}
    producttype={APP:'wrapper.application',EXT:'wrapper.app-extension',TEST:'wrapper.cfbundle'}

    targets=[];products=[]
    for spec in specs:
        name=spec['name']
        sourcebuilds=[obj('build:'+name+path,'isa = PBXBuildFile; fileRef = '+file(path,'sourcecode.swift')+';') for path in spec['sources']]
        src=obj('sources:'+name,'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = '+array(sourcebuilds)+'; runOnlyForDeploymentPostprocessing = 0;')
        resbuilds=[]
        for path in spec['resources']:
            kind='folder.assetcatalog' if path.endswith('xcassets') else 'folder' if path.endswith('/Data') else 'text.json' if path.endswith('.json') else 'text.plist.xml'
            resbuilds.append(obj('resource:'+name+path,'isa = PBXBuildFile; fileRef = '+file(path,kind)+';'))
        res=obj('resources:'+name,'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = '+array(resbuilds)+'; runOnlyForDeploymentPostprocessing = 0;')
        fw=obj('frameworks:'+name,'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
        product=obj('product:'+name,'isa = PBXFileReference; explicitFileType = '+producttype[spec['type']]+'; includeInIndex = 0; path = '+q(spec['product'])+'; sourceTree = BUILT_PRODUCTS_DIR;')
        products.append(product)
        values={'PRODUCT_NAME':name,'SWIFT_VERSION':'5.0','TARGETED_DEVICE_FAMILY':'1','IPHONEOS_DEPLOYMENT_TARGET':'17.0','CODE_SIGN_STYLE':'Automatic',
                'SWIFT_STRICT_CONCURRENCY':'targeted','GENERATE_INFOPLIST_FILE':'NO','SDKROOT':'iphoneos','SUPPORTED_PLATFORMS':'iphoneos iphonesimulator',
                'LD_RUNPATH_SEARCH_PATHS':'$(inherited) @executable_path/Frameworks','ENABLE_USER_SCRIPT_SANDBOXING':'YES'}|spec['settings']
        configs=[]
        for variant in ['Debug','Release']:
            v=values|{'SWIFT_OPTIMIZATION_LEVEL':'-Onone' if variant=='Debug' else '-O','ENABLE_TESTABILITY':'YES' if variant=='Debug' else 'NO',
                      'SWIFT_ACTIVE_COMPILATION_CONDITIONS':'DEBUG' if variant=='Debug' else ''}
            configs.append(obj('config:'+name+variant,'isa = XCBuildConfiguration; baseConfigurationReference = '+config+'; buildSettings = '+settings(v)+'; name = '+variant+';'))
        configlist=obj('configs:'+name,'isa = XCConfigurationList; buildConfigurations = '+array(configs)+'; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
        dependencies=[];phases=[src,fw,res]
        needs=extensions if name=='Omen' else ['Omen'] if name=='OmenTests' else []
        for dependency in needs:
            proxy=obj('proxy:'+name+':'+dependency,'isa = PBXContainerItemProxy; containerPortal = '+ident('project')+'; proxyType = 1; remoteGlobalIDString = '+targetids[dependency]+'; remoteInfo = '+dependency+';')
            dependencies.append(obj('dependency:'+name+':'+dependency,'isa = PBXTargetDependency; target = '+targetids[dependency]+'; targetProxy = '+proxy+';'))
        if name=='Omen':
            embeds=[obj('embed:file:'+e,'isa = PBXBuildFile; fileRef = '+ident('product:'+e)+'; settings = {ATTRIBUTES = (RemoveHeadersOnCopy,);};') for e in extensions]
            phases.append(obj('embed:phase','isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = '+array(embeds)+'; name = "Embed App Extensions"; runOnlyForDeploymentPostprocessing = 0;'))
        targets.append(obj('target:'+name,'isa = PBXNativeTarget; buildConfigurationList = '+configlist+'; buildPhases = '+array(phases)+'; buildRules = (); dependencies = '+array(dependencies)+'; name = '+name+'; productName = '+name+'; productReference = '+product+'; productType = '+q(spec['type'])+';'))
    productgroup=obj('products','isa = PBXGroup; children = '+array(products)+'; name = Products; sourceTree = "<group>";')
    group=obj('main','isa = PBXGroup; children = '+array(rootchildren+[productgroup])+'; sourceTree = "<group>";')
    configs=[]
    for variant in ['Debug','Release']:
        configs.append(obj('projectconfig:'+variant,'isa = XCBuildConfiguration; buildSettings = '+settings({'CLANG_ENABLE_MODULES':'YES','CLANG_ENABLE_OBJC_ARC':'YES','SWIFT_VERSION':'5.0','IPHONEOS_DEPLOYMENT_TARGET':'17.0','DEBUG_INFORMATION_FORMAT':'dwarf' if variant=='Debug' else 'dwarf-with-dsym','GCC_OPTIMIZATION_LEVEL':'0' if variant=='Debug' else 's'})+'; name = '+variant+';'))
    configlist=obj('projectconfigs','isa = XCConfigurationList; buildConfigurations = '+array(configs)+'; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
    root=obj('project','isa = PBXProject; attributes = {LastUpgradeCheck = 1500;}; buildConfigurationList = '+configlist+'; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (de,Base,en); mainGroup = '+group+'; productRefGroup = '+productgroup+'; projectDirPath = ""; projectRoot = ""; targets = '+array(targets)+';')
    (project/'project.pbxproj').write_text('// !$*UTF8*$!\n{archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'+''.join(k+' = {'+v+'};\n' for k,v in objects.items())+'}; rootObject = '+root+';}',encoding='utf8')
    def buildref(name): return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{targetids[name]}" BuildableName="{name}.app" BlueprintName="{name}" ReferencedContainer="container:Omen.xcodeproj"/>'
    scheme=f'''<?xml version="1.0" encoding="UTF-8"?><Scheme LastUpgradeVersion="1500" version="1.3"><BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{buildref('Omen')}</BuildActionEntry></BuildActionEntries></BuildAction><TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{targetids['OmenTests']}" BuildableName="OmenTests.xctest" BlueprintName="OmenTests" ReferencedContainer="container:Omen.xcodeproj"/></TestableReference></Testables></TestAction><LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildref('Omen')}</BuildableProductRunnable></LaunchAction><ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildref('Omen')}</BuildableProductRunnable></ProfileAction><AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/></Scheme>'''
    (project/'xcshareddata/xcschemes/Omen.xcscheme').write_text(scheme,encoding='utf8')
    print(f'Generated Xcode project: {len(objects)} objects, {len(specs)} targets ({len(extensions)} extensions). Not built.')

if __name__=='__main__':main()
