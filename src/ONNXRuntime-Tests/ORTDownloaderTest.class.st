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
