"
I say how much memory the process of the VM has, as the operating system sees it: the memory of ONNX Runtime is not in the image, so the VM cannot count it.

Example:

	ORTProcessMemory new residentBytes
"
Class {
	#name : 'ORTProcessMemory',
	#superclass : 'Object',
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'private - Windows' }
ORTProcessMemory >> memoryOf: aProcess into: aByteArray size: aSize [

	^ self ffiCall: #( int K32GetProcessMemoryInfo #( int64 aProcess #, void #* aByteArray #, uint32 aSize ) ) module: 'kernel32.dll'
]

{ #category : 'accessing' }
ORTProcessMemory >> pageSize [

	^ (LibC resultOfCommand: 'getconf PAGESIZE') trimBoth asInteger
]

{ #category : 'accessing' }
ORTProcessMemory >> residentBytes [
	"Linux says it in a file, macOS through the command ps, and Windows through a function."

	| file |
	OSPlatform current isWindows ifTrue: [ ^ self windowsResidentBytes ].
	file := '/proc/self/statm' asFileReference.
	^ file exists
		  ifTrue: [ (file readStreamDo: [ :stream | (stream upToEnd substrings at: 2) asInteger ]) * self pageSize ]
		  ifFalse: [ (LibC resultOfCommand: 'ps -o rss= -p $PPID') trimBoth asInteger * 1024 ]
]

{ #category : 'private - Windows' }
ORTProcessMemory >> windowsResidentBytes [
	"The structure PROCESS_MEMORY_COUNTERS has 72 bytes. They begin with its own size, and WorkingSetSize is at 16. The process -1 is the one that calls."

	| counters |
	counters := ByteArray new: 72.
	counters uint32AtOffset: 0 put: counters size.
	(self memoryOf: -1 into: counters size: counters size) = 0 ifTrue: [
		self error: 'Windows does not say how much memory the process has' ].
	^ counters uint64AtOffset: 16
]
