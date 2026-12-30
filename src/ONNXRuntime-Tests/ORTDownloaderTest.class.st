"
I check the choice of the archive, its checksum and how it is unpacked. I download nothing.

Instance variables:
- directory: a directory in memory
"
Class {
	#name : 'ORTDownloaderTest',
	#superclass : 'TestCase',
	#instVars : [
		'directory'
	],
	#category : 'ONNXRuntime-Tests-Native',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Native'
}

{ #category : 'private' }
ORTDownloaderTest >> bytesOf: aFile [

	^ aFile binaryReadStreamDo: [ :stream | stream upToEnd ]
]

{ #category : 'running' }
ORTDownloaderTest >> setUp [

	super setUp.
	directory := FileSystem memory workingDirectory
]

{ #category : 'private' }
ORTDownloaderTest >> smallArchive [
	"Made with tar -czf: two files, two directories and a link."

	^ 'H4sIALfTKmsAA+2VUQrCMAxAd5ReQE22pT2A7EMQfzzBBoJCWcEp7PhWN2FMmI6ZFTHvp+1Pm+a1iSvLeoGriBMAMETqPnr6Y7NASjAmQq2NAoSETKSINaqWa3XJzz6Uqfv0L/cjuMb/drPOdvuM5wyfD52mQ/6p5x8f/ic7+YQ/9388WOtCByEEo/3/9lTw9YDx9R/9XOr/HHT8F8uKpxKM9x+n2vuPc66IOoj/p3+2bL/p/77bv/x/A4n0/zlQgvB96tDvWhAEQRjmBmvMwXcAFAAA'
		  base64Decoded
]

{ #category : 'tests' }
ORTDownloaderTest >> testArchiveWithAnotherChecksumIsRefused [

	| file downloader |
	file := directory / 'archive.tgz'.
	file binaryWriteStreamDo: [ :stream | stream nextPutAll: self smallArchive ].
	downloader := ORTDownloader new
		              target: 'Linux x64';
		              directory: directory / 'installed';
		              yourself.
	self
		should: [ downloader install: file ]
		raise: ORTLibraryError
		whoseDescriptionIncludes: downloader checksum
		description: 'It gives the checksum that it expects'.
	self deny: (directory / 'installed') exists
]

{ #category : 'tests' }
ORTDownloaderTest >> testEachArchiveHasAnAddressAndAChecksum [

	ORTDownloader archives keysDo: [ :target |
			| downloader |
			downloader := ORTDownloader new
				              target: target;
				              yourself.
			self assert: (downloader url includesSubstring: '/v1.32.0/onnxruntime-').
			self assert: downloader checksum size equals: 64 ]
]

{ #category : 'tests' }
ORTDownloaderTest >> testInstallingAgainWhileTheFileIsUsed [
	"The same bytes are not written again. Windows does not let anybody replace a file that is used, and the other systems do."

	| file downloader |
	file := FileLocator temp asFileReference / UUID new asString / 'library'.
	downloader := ORTDownloader new.
	[
		downloader write: #[ 1 2 3 ] to: file.
		file binaryReadStreamDo: [ :stream |
				downloader write: #[ 1 2 3 ] to: file.
				OSPlatform current isWindows
					ifFalse: [ downloader write: #[ 1 2 4 ] to: file ]
					ifTrue: [
							self
								should: [ downloader write: #[ 1 2 4 ] to: file ]
								raise: ORTLibraryError
								whoseDescriptionIncludes: 'cannot be replaced'
								description: 'It says why' ].
				self assert: file parent children size equals: 1 ].
		downloader write: #[ 1 2 4 ] to: file.
		self assert: (self bytesOf: file) equals: #[ 1 2 4 ] ] ensure: [ file parent ensureDeleteAll ]
]

{ #category : 'tests' }
ORTDownloaderTest >> testReplacing [

	| file downloader |
	file := directory / 'library'.
	downloader := ORTDownloader new.
	#( #[ 1 2 3 ] #[ 1 2 4 ] #[ 1 ] ) do: [ :bytes |
			downloader write: bytes to: file.
			self assert: (self bytesOf: file) equals: bytes.
			self assert: file parent children size equals: 1 ]
]

{ #category : 'tests' }
ORTDownloaderTest >> testTarCutShort [

	| bytes |
	bytes := (GZipReadStream on: self smallArchive) upToEnd.
	self should: [ (ORTTarReader on: (bytes first: 1100) readStream) filesDo: [ :file :contents |  ] ] raise: ORTLibraryError
]

{ #category : 'tests' }
ORTDownloaderTest >> testTarFiles [

	| files |
	files := OrderedCollection new.
	(ORTTarReader on: (GZipReadStream on: self smallArchive)) filesDo: [ :file :contents | files add: file -> contents value ].
	self assert: (files collect: [ :each | each key ] as: Array) equals: #( 'onnx-1/LICENSE' 'onnx-1/lib/a.so' ).
	self assert: files first value utf8Decoded equals: 'hello'.
	self assert: files last value size equals: 600
]

{ #category : 'tests' }
ORTDownloaderTest >> testTarFilesThatNobodyReads [

	| names |
	names := OrderedCollection new.
	(ORTTarReader on: (GZipReadStream on: self smallArchive)) filesDo: [ :file :contents | names add: file ].
	self assert: names asArray equals: #( 'onnx-1/LICENSE' 'onnx-1/lib/a.so' )
]

{ #category : 'tests' }
ORTDownloaderTest >> testTargetWithoutAnArchive [

	| downloader |
	downloader := ORTDownloader new
		              target: 'macOS x64';
		              directory: directory;
		              yourself.
	self should: [ downloader download ] raise: ORTLibraryError withExceptionDo: [ :error |
			self assert: (error messageText includesSubstring: 'no archive for macOS x64').
			self assert: (error messageText includesSubstring: 'ORTLibrary path:') ]
]
