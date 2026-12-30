"
I download the official release of ONNX Runtime that this binding is written for, and unpack its library. Nothing in this project calls me: a download happens only when you ask for it.

I refuse an archive whose SHA-256 is not the one written in my code. I keep the library, its two C headers, its licence and its notices.

Example:

	ORTDownloader new download

The library is then found without a path. To put it in another place, or to use an archive that you already have:

	ORTDownloader new
		directory: '/opt/onnxruntime' asFileReference;
		install: '/tmp/onnxruntime-linux-x64-1.32.0.tgz' asFileReference.
	ORTLibrary path: '/opt/onnxruntime'

Instance variables:
- target: the system and the processor, such as 'Linux x64'
- directory: where to unpack
"
Class {
	#name : 'ORTDownloader',
	#superclass : 'Object',
	#instVars : [
		'target',
		'directory'
	],
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'accessing' }
ORTDownloader class >> archives [
	"For each system and processor, the name of the archive in the release and its SHA-256, as GitHub gives them."

	^ {
		  ('Linux arm64'
		   -> #( 'onnxruntime-linux-aarch64-1.32.0.tgz' '81a46251dd90da4122f4b9ceb4433f836fbc79ee1eddffca7c09033af81a1939' )).
		  ('Linux x64' -> #( 'onnxruntime-linux-x64-1.32.0.tgz' 'bb169b7e374731730d2ae406fb39de7be4b315f413a9132efe896261c31bb503' )).
		  ('macOS arm64' -> #( 'onnxruntime-osx-arm64-1.32.0.tgz' '8ddca23f532b9d4fbb279ba9b08dab6c0ac94fdc9aec2eb44a1db7049216c043' )).
		  ('Windows arm64' -> #( 'onnxruntime-win-arm64-1.32.0.zip' '5eacf4eb3bee0cc99e280ddef563c90c561de61b1e08809fe648922326e3ce50' )).
		  ('Windows x64' -> #( 'onnxruntime-win-x64-1.32.0.zip' 'aaa1d04fcf86bd31e84b90bc0cbde80e632bd0720dcc5d8ba05c4fe45c09d127' )) }
		  asDictionary
]

{ #category : 'accessing' }
ORTDownloader class >> defaultDirectory [

	^ FileLocator localDirectory asFileReference / 'onnxruntime' / self version
]

{ #category : 'accessing' }
ORTDownloader class >> version [

	^ '1.32.0'
]

{ #category : 'private' }
ORTDownloader >> archive [

	^ self class archives at: target ifAbsent: [
			  ORTLibraryError signal:
				  ('The release {1} of ONNX Runtime has no archive for {2}, only for {3}. Build the library from its source, and give its path with ORTLibrary path:.'
					   format: {
							   self class version.
							   target.
							   (', ' join: self class archives keys sorted) }) ]
]

{ #category : 'accessing' }
ORTDownloader >> archiveName [

	^ self archive first
]

{ #category : 'accessing' }
ORTDownloader >> checksum [

	^ self archive second
]

{ #category : 'accessing' }
ORTDownloader >> directory [

	^ directory
]

{ #category : 'accessing' }
ORTDownloader >> directory: aFile [

	directory := aFile asFileReference
]

{ #category : 'downloading' }
ORTDownloader >> download [
	"Download the archive, check it, unpack it, and answer the library."

	| file url |
	url := self url.
	directory ensureCreateDirectory.
	file := directory / self archiveName.
	^ [
		  [
			  ZnClient new
				  enforceHttpSuccess: true;
				  url: url;
				  downloadTo: file ]
			  on: Error
			  do: [ :error |
					  ORTLibraryError signal: ('{1} cannot be downloaded: {2}' format: {
								   url.
								   error description }) ].
		  self install: file ] ensure: [ file ensureDelete ]
]

{ #category : 'initialization' }
ORTDownloader >> initialize [

	super initialize.
	target := ORTBinaryFormat thisTarget.
	directory := self class defaultDirectory
]

{ #category : 'downloading' }
ORTDownloader >> install: anArchive [
	"Check an archive of the release that is already on the disk, unpack it, and answer the library."

	| bytes found |
	bytes := anArchive asFileReference binaryReadStreamDo: [ :stream | stream upToEnd ].
	found := (SHA256 hashMessage: bytes) hex.
	found = self checksum ifFalse: [
			ORTLibraryError signal:
				('{1} is not the archive {2} of ONNX Runtime {3}, or it is damaged: its SHA-256 is {4} instead of {5}.' format: {
						 anArchive asFileReference fullName.
						 self archiveName.
						 self class version.
						 found.
						 self checksum }) ].
	(self archiveName endsWith: '.zip')
		ifTrue: [ self unzip: bytes ]
		ifFalse: [ self untar: bytes ].
	^ directory / 'lib' / self libraryName
]

{ #category : 'private' }
ORTDownloader >> is: aFile sameAs: bytes [

	^ aFile exists and: [ aFile size = bytes size and: [ (aFile binaryReadStreamDo: [ :stream | stream upToEnd ]) = bytes ] ]
]

{ #category : 'private' }
ORTDownloader >> libraryName [

	(target beginsWith: 'Windows') ifTrue: [ ^ 'onnxruntime.dll' ].
	^ (target beginsWith: 'macOS')
		  ifTrue: [ 'libonnxruntime.dylib' ]
		  ifFalse: [ 'libonnxruntime.so' ]
]

{ #category : 'private' }
ORTDownloader >> namesInArchive [
	"What to unpack, and under which name. In the archives for Linux the short name of the library is a link."

	| library names |
	library := 'lib/' , self libraryName.
	names := {
		         ('lib/libonnxruntime.so.' , self class version -> library).
		         (('lib/libonnxruntime.{1}.dylib' format: { self class version }) -> library).
		         ('lib/onnxruntime.dll' -> library) } asDictionary.
	#( 'include/onnxruntime_c_api.h' 'include/onnxruntime_ep_c_api.h' 'include/onnxruntime_error_code.h'
	   'LICENSE' 'Privacy.md' 'ThirdPartyNotices.txt' ) do: [ :name | names at: name put: name ].
	^ names
]

{ #category : 'private' }
ORTDownloader >> refuseToReplace: aFile [

	ORTLibraryError signal:
		('{1} cannot be replaced: a program has loaded it, perhaps this image. Start this image again and download before you use ONNX Runtime, or choose another directory.'
			 format: { aFile fullName })
]

{ #category : 'accessing' }
ORTDownloader >> target: aString [

	target := aString
]

{ #category : 'private' }
ORTDownloader >> unpack: aName contents: aBlock [
	"The names in the archive begin with its own directory."

	self namesInArchive
		at: ((aName copyReplaceAll: '\' with: '/') copyAfter: $/)
		ifPresent: [ :name | self write: aBlock value to: (directory resolve: name) ]
]

{ #category : 'private' }
ORTDownloader >> untar: bytes [

	(ORTTarReader on: (GZipReadStream on: bytes)) filesDo: [ :name :contents | self unpack: name contents: contents ]
]

{ #category : 'private' }
ORTDownloader >> unzip: bytes [

	(ZipArchive new readFrom: bytes readStream) members do: [ :member |
		self unpack: member fileName contents: [ member contents asByteArray ] ]
]

{ #category : 'accessing' }
ORTDownloader >> url [

	^ 'https://github.com/microsoft/onnxruntime/releases/download/v{1}/{2}' format: {
			  self class version.
			  self archiveName }
]

{ #category : 'private' }
ORTDownloader >> write: bytes to: aFile [
	"A file gets its name when it is complete. One that is there already and has the same bytes stays: Windows refuses to replace a library that a program has loaded."

	| partial |
	(self is: aFile sameAs: bytes) ifTrue: [ ^ self ].
	partial := aFile parent / (aFile basename , '.part').
	aFile parent ensureCreateDirectory.
	partial ensureDelete.
	partial binaryWriteStreamDo: [ :stream | stream nextPutAll: bytes ].
	[ aFile ensureDelete ]
		on: CannotDeleteFileException
		do: [ :error |
				partial ensureDelete.
				self refuseToReplace: aFile ].
	partial renameTo: aFile basename
]
