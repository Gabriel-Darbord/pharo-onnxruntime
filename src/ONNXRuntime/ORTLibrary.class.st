"
I am the native library of ONNX Runtime: a file that I check before I load it. I say what to do when it is absent, was built for another system or processor, or is too old.

My class finds the file, in this order:
1. the path given to `ORTLibrary path:`
2. the path in the environment variable ONNXRUNTIME_LIBRARY
3. the directory where ORTDownloader puts it
4. the directories of the system where package managers put libraries

The first two are the user's choice: when nothing is there, it is an error, and the next ones are not tried.

Example:

	ORTLibrary path: '/opt/onnxruntime/lib/libonnxruntime.dylib'.
	ORTRuntime current version ""'1.32.0'""

Instance variables:
- file: the file of the library
- apiVersion: the version of the C API to ask for
"
Class {
	#name : 'ORTLibrary',
	#superclass : 'Object',
	#instVars : [
		'file',
		'apiVersion'
	],
	#classInstVars : [
		'path'
	],
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'finding' }
ORTLibrary class >> advice [

	^ 'Give its path with: ORTLibrary path: ''/path/to/{1}''. Or download the release {2} with: ORTDownloader new download.' format:
		  {
			  self fileNames first.
			  ORTDownloader version }
]

{ #category : 'finding' }
ORTLibrary class >> directories [
	"Where to look when the user gave no path. On Windows not in the system directory: Windows keeps there an older library of its own."

	^ { ORTDownloader defaultDirectory } , (self systemDirectories collect: [ :each | each asFileReference ])
]

{ #category : 'private' }
ORTLibrary class >> fileIn: aDirectory [
	"The library in a directory, or in its directory lib, as in the archives of the releases. Nil when there is none."

	{
		aDirectory.
		(aDirectory / 'lib') } do: [ :directory |
		self fileNames do: [ :fileName | (directory / fileName) exists ifTrue: [ ^ directory / fileName ] ] ].
	^ nil
]

{ #category : 'finding' }
ORTLibrary class >> fileNames [
	"The names of the library on this system. The one with a version comes with a package that has no headers."

	OSPlatform current isMacOS ifTrue: [ ^ #( 'libonnxruntime.dylib' 'libonnxruntime.1.dylib' ) ].
	OSPlatform current isWindows ifTrue: [ ^ #( 'onnxruntime.dll' ) ].
	^ #( 'libonnxruntime.so' 'libonnxruntime.so.1' )
]

{ #category : 'finding' }
ORTLibrary class >> find [
	"The library to use, or an error that says where I looked."

	path ifNotNil: [ :given | ^ self libraryAt: given chosenBy: 'ORTLibrary path:' ].
	OSEnvironment current
		at: self variableName
		ifPresent: [ :given | ^ self libraryAt: given asFileReference chosenBy: 'the environment variable ' , self variableName ].
	self directories do: [ :directory | (self fileIn: directory) ifNotNil: [ :file | ^ self on: file ] ].
	ORTLibraryNotFoundError signal: ('There is no ONNX Runtime library in: {1}. {2}' format: {
				 (self directories collect: [ :each | each fullName ] as: Array) asCommaString.
				 self advice })
]

{ #category : 'private' }
ORTLibrary class >> libraryAt: aFile chosenBy: aString [

	| file |
	file := aFile isDirectory
		        ifTrue: [ self fileIn: aFile ]
		        ifFalse: [ aFile ].
	(file isNotNil and: [ file exists ]) ifFalse: [
			ORTLibraryNotFoundError signal: ('There is no ONNX Runtime library at {1}, the path given by {2}. {3}' format: {
						 aFile fullName.
						 aString.
						 self advice }) ].
	^ self on: file
]

{ #category : 'instance creation' }
ORTLibrary class >> on: aFile [

	^ self on: aFile apiVersion: ORTApiDeclarations apiVersion
]

{ #category : 'instance creation' }
ORTLibrary class >> on: aFile apiVersion: aNumber [

	^ self new
		  file: aFile asFileReference apiVersion: aNumber;
		  yourself
]

{ #category : 'finding' }
ORTLibrary class >> path [

	^ path
]

{ #category : 'finding' }
ORTLibrary class >> path: aFileOrNil [
	"Use this library from now on: a file, or a directory that holds it. With nil, look for it again.
	What was opened with another library goes on with that one."

	path := aFileOrNil ifNotNil: [ :given | given asFileReference ].
	ORTRuntime reset
]

{ #category : 'finding' }
ORTLibrary class >> systemDirectories [

	OSPlatform current isMacOS ifTrue: [ ^ #( '/opt/homebrew/lib' '/usr/local/lib' ) ].
	OSPlatform current isWindows ifTrue: [ ^ #(  ) ].
	^ #( '/usr/local/lib' '/usr/lib' '/usr/lib64' ) , (ORTBinaryFormat thisTarget = 'Linux x64'
		   ifTrue: [ #( '/usr/lib/x86_64-linux-gnu' ) ]
		   ifFalse: [ #( '/usr/lib/aarch64-linux-gnu' ) ])
]

{ #category : 'finding' }
ORTLibrary class >> variableName [

	^ 'ONNXRUNTIME_LIBRARY'
]

{ #category : 'accessing' }
ORTLibrary >> apiVersion [

	^ apiVersion
]

{ #category : 'private' }
ORTLibrary >> baseSymbol [

	^ [ ExternalAddress loadSymbol: 'OrtGetApiBase' module: file fullName ]
		  on: Error
		  do: [ :error |
				  ORTLibraryError signal:
					  ('{1} cannot be loaded as ONNX Runtime: it lacks the function OrtGetApiBase, or a library that it needs is absent. {2}'
						   format: {
								   file fullName.
								   self class advice }) ]
]

{ #category : 'private' }
ORTLibrary >> baseTable [
	"The only symbol that the library exports answers the first of the two tables."

	| function |
	function := TFExternalFunction
		            fromAddress: self baseSymbol
		            definition: (TFFunctionDefinition parameterTypes: #(  ) returnType: TFBasicType pointer).
	^ ORTFunctionTable
		  on: (TFSameThreadRunner uniqueInstance invokeFunction: function withArguments: #(  ))
		  entries: ORTApiEntry base
]

{ #category : 'private' }
ORTLibrary >> checkTarget [
	"Loading a library of another system or processor fails without a reason: say it before."

	| targets |
	targets := (ORTBinaryFormat readFile: file) targets.
	(targets includes: ORTBinaryFormat thisTarget) ifTrue: [ ^ self ].
	ORTWrongArchitectureError signal: ('{1} is {2}, and this VM needs a library for {3}. {4}' format: {
				 file fullName.
				 (targets ifEmpty: [ 'no native library' ] ifNotEmpty: [ 'a library for ' , (targets joinUsing: ' and ') ]).
				 ORTBinaryFormat thisTarget.
				 self class advice })
]

{ #category : 'private' }
ORTLibrary >> disableTelemetry [
	"The library reads this variable when it starts, to send no usage events to Microsoft."

	OSEnvironment current setEnv: 'ORT_DISABLE_TELEMETRY' value: '1'
]

{ #category : 'accessing' }
ORTLibrary >> file [

	^ file
]

{ #category : 'initialization' }
ORTLibrary >> file: aFileReference apiVersion: aNumber [

	file := aFileReference.
	apiVersion := aNumber
]

{ #category : 'loading' }
ORTLibrary >> table [
	"Load the library and answer its function table, for the version of the C API that I ask for."

	| base address |
	self checkTarget.
	self disableTelemetry.
	base := self baseTable.
	address := base call: 'GetApi' with: { apiVersion }.
	address isNull ifTrue: [
			ORTLibraryTooOldError signal:
				('{1} is ONNX Runtime {2}, which has no version {3} of the C API. This binding needs the release {4} or a newer one. {5}'
					 format: {
							 file fullName.
							 (base call: 'GetVersionString' with: #(  )) utf8StringFromCString.
							 apiVersion.
							 ORTDownloader version.
							 self class advice }) ].
	^ ORTFunctionTable on: address entries: ORTApiEntry api
]

{ #category : 'loading' }
ORTLibrary >> version [
	"The version of the release, such as 1.32.0"

	^ (self baseTable call: 'GetVersionString' with: #(  )) utf8StringFromCString
]
