"""Generate a standalone, dependency-free Xcode application target."""
from pathlib import Path
import json,sys
path=Path('SolPhone.xcodeproj')
path.mkdir(exist_ok=True)
objects={}
def put(kind,**kw):
    key='%024X'%(len(objects)+1)
    objects[key]=dict(isa=kind,**kw)
    return key
def group(files):
    return put('PBXGroup',children=files,sourceTree='<group>')
def phase(kind,items):
    return put('PBX'+kind+'BuildPhase',buildActionMask=2147483647,
               files=[put('PBXBuildFile',fileRef=x) for x in items],runOnlyForDeploymentPostprocessing=0)
def configs(settings):
    cs=[]
    for name in ('Debug','Release'):
        opts=dict(settings)
        if 'PRODUCT_NAME' in opts:
            opts.update(SWIFT_OPTIMIZATION_LEVEL='-O',GCC_OPTIMIZATION_LEVEL='3')
        cs.append(put('XCBuildConfiguration',name=name,buildSettings=opts))
    return put('XCConfigurationList',buildConfigurations=cs,defaultConfigurationIsVisible=0,defaultConfigurationName='Release')
files=[];src=[];res=[]
for f in sorted(Path('App').glob('*.swift'))+sorted(Path('Core').glob('*'))+[Path('Resources/model.bin'),Path('Resources/functions.bin'),Path('Resources/tokenizer.json'),Path('Resources/Sol-notes.json'),Path('LICENSE'),Path('App/Assets.xcassets')]:
    if '--without-model' in sys.argv and f.parent == Path("Resources"): continue
    if f.name.startswith('.'): continue
    kind={'.swift':'sourcecode.swift','.c':'sourcecode.c.c','.h':'sourcecode.c.h','.xcassets':'folder.assetcatalog','.json':'text.json'}.get(f.suffix,'file')
    ref=put('PBXFileReference',lastKnownFileType=kind,path=str(f),sourceTree='<group>')
    files.append(ref)
    if f.suffix in ('.swift','.c'):src.append(ref)
    elif f.suffix!='.h':res.append(ref)
app=put('PBXFileReference',explicitFileType='wrapper.application',path='SolPhone.app',sourceTree='BUILT_PRODUCTS_DIR')
products=group([app])
settings=dict(PRODUCT_NAME='SolPhone',PRODUCT_BUNDLE_IDENTIFIER='one.system42.solphone',SWIFT_VERSION='5.0',
              TARGETED_DEVICE_FAMILY='1',SUPPORTED_PLATFORMS='iphoneos iphonesimulator',SDKROOT='iphoneos',
              IPHONEOS_DEPLOYMENT_TARGET='17.0',GENERATE_INFOPLIST_FILE='YES',INFOPLIST_KEY_CFBundleDisplayName='Sol',INFOPLIST_KEY_NSLocationWhenInUseUsageDescription='Show a single location fix when requested.',INFOPLIST_KEY_NSMotionUsageDescription='Measure motion on request.',INFOPLIST_KEY_NSMicrophoneUsageDescription='Include sound when you record local video.',INFOPLIST_KEY_NSCameraUsageDescription='Record video locally when requested.',
              INFOPLIST_KEY_UILaunchScreen_Generation='YES',INFOPLIST_KEY_UIApplicationSceneManifest_Generation='YES',
              INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone='UIInterfaceOrientationPortrait',
              ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon',
              SWIFT_OBJC_BRIDGING_HEADER='Core/Sol.h',OTHER_LDFLAGS=['-framework','Accelerate'],
              GCC_PREPROCESSOR_DEFINITIONS=['ACCELERATE_NEW_LAPACK=1'],MARKETING_VERSION='6.2',CURRENT_PROJECT_VERSION='12')
target=put('PBXNativeTarget',name='SolPhone',productName='SolPhone',productReference=app,
    productType='com.apple.product-type.application',buildConfigurationList=configs(settings),
    buildPhases=[phase('Sources',src),phase('Frameworks',[]),phase('Resources',res)],buildRules=[],dependencies=[])
project=put('PBXProject',compatibilityVersion='Xcode 14.0',developmentRegion='en',knownRegions=['en','Base'],
            buildConfigurationList=configs(dict(CLANG_ENABLE_MODULES='YES',ENABLE_USER_SCRIPT_SANDBOXING='YES')),
            mainGroup=group(files+[products]),productRefGroup=products,projectDirPath='',projectRoot='',targets=[target])
(path/'project.pbxproj').write_text(json.dumps(dict(archiveVersion='1',classes={},objectVersion='56',objects=objects,rootObject=project),indent=2))
