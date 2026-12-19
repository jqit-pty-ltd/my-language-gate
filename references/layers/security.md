# Security Layer

Classification: Internal

**Contents**

- Protected Terms
- Substitutions
- Claims We Never Make
- Words That Need Their Evidence

A layer is a file the skill loads on top of a style. Ask for it with `-security` in a skill call, or with `-Layer security` in the checker. It adds words to refuse and words that need their evidence. It changes no sentence rule of the style: a sentence that breaks the style gets the same finding with and without the layer.

The style sets the sentences. This layer sets the words, because the reader of security copy is a security or risk professional and distrusts an absolute claim. The checker reads each `_Avoid_` line below as a hard substitution under the glossary rule. It has no condition syntax. So a word that the draft allowed in one case is refused as a bare word. The case sits in the line under it.

## Protected Terms

Use these exactly, and never swap them for a plainer word. Secure by Design is the practice and the product name, always capitalised this way. The activity is threat modelling (Australian spelling). The rest of the terms of the trade are these.

- **Attack path**: the route from a threat actor to an asset, written "from -> to".

- **Attack surface**: the points where a system can be reached.

- **Inherent risk**: risk before the recommended controls.

- **Likelihood** and **impact**: the two inputs of a risk rating.

- **Control mapping**: linking a risk to the controls that treat it.

- **Control exemption**: an agreed exception to a control, with an owner.

- **Data classification**: the sensitivity level of data (Public, Internal, Confidential, Restricted).

- **Third-party risk** and **vendor risk assessment**: risk from a supplier.

- **Assurance evidence**: what a vendor provides to show a control works. Examples are an ISO 27001 certificate, a SOC 2 Type II report or a penetration test report.

- **Attestation**: a formal statement by an independent party.

- **Deviation**: a design choice that departs from a standard, raised as a risk with a proposed owner.

- **Baseline**: the named public standard used when the user supplies none.

The glossary below adds the common terms of the trade. Every meaning is written in our own words, against two public glossaries. The first is the Information Security Manual glossary of the Australian Signals Directorate (ASD). The second is the NIST CSRC glossary, which the computer security resource centre of the US National Institute of Standards and Technology keeps. No meaning is copied from either source.

An entry is the term, its short form in brackets where it has one, and one plain line of meaning. Where a looser word is wrong, the entry also names the word to avoid. The checker refuses each avoid word and names the term to write instead.

### Core Ideas

**Confidentiality**:
Keeping information from anyone who is not allowed to see it.

**Integrity**:
Keeping information and systems accurate, so that only people who are allowed can change them.

**Availability**:
Making sure that people who are allowed can reach a system or its data when they need it.

**Information security**:
Protecting information, in any form, so that it stays confidential, accurate and available.

**Cyber security**:
Protecting connected systems, networks and data from attack and misuse.

**Threat**:
Anything that could cause harm to a system or its data.

**Risk**:
The chance that a threat uses a weakness, together with the harm that would follow.

**Exploit**:
A method or tool that uses a weakness to make a system act in a way its owner did not intend.
_Avoid_: hack tool

**Defence in depth**:
Layering several different controls, so that one failing does not leave the asset open.

**Least privilege**:
Giving each person or program only the access the work needs, and no more.

**Separation of duties**:
Splitting a sensitive task between people, so that no one person can complete it alone.

**Zero trust**:
A design approach that trusts no user or device by default and checks every request.

**Security incident**:
An event that harms, or could harm, the secrecy, accuracy or availability of information or systems.

**Data breach**:
An incident in which someone who was not allowed sees, copies or takes information.

### Identity and Access

**Authentication**:
Checking that a person or a system is who it claims to be.

**Authorisation**:
Deciding what a person or a system that has proved who it is may do.

**Multi-factor authentication (MFA)**:
Signing in with two or more different kinds of proof, such as a password and a code from a phone.
_Avoid_: two-step login, second password

**Single sign-on (SSO)**:
One sign-in that gives access to several connected services.

**Password**:
A secret string of characters used to prove identity.

**Password manager**:
A tool that stores and fills in passwords, protected by one strong main secret.

**Credential**:
Anything used to prove identity, such as a password, a token or a certificate.

**Brute force attack**:
Trying every possible password or key until one works.

**Access control**:
The rules and tools that decide who or what may use a resource.

**Role-based access control (RBAC)**:
Giving access by a person's job role instead of person by person.

**Privileged account**:
An account that can change settings, other accounts or data beyond what a normal user can.

**Privilege escalation**:
Gaining more access than was granted, often by using a weakness.

**Biometrics**:
Using a feature of the body, such as a fingerprint or a face, to prove identity.

### Cryptography

**Encryption**:
Turning data into a form that only someone with the right key can read.
_Avoid_: scrambling

**Decryption**:
Turning data that encryption protected back into a readable form with the right key.

**Encryption at rest**:
Encrypting data where it is stored, such as on a disk or in a database.

**Encryption in transit**:
Encrypting data while it moves between systems, such as across a network.

**End-to-end encryption (E2EE)**:
Encryption in which only the sender and the receiver can read a message, not the service between them.

**Cryptographic key**:
The secret value that encryption and decryption need.
_Avoid_: secret code

**Key management**:
Creating, storing, rotating and retiring cryptographic keys safely.

**Public key infrastructure (PKI)**:
The people, tools and rules that issue and manage digital certificates and key pairs.

**Digital certificate**:
An electronic document that ties a public key to an identity, signed by a trusted issuer.

**Certificate authority (CA)**:
A trusted organisation that issues and signs digital certificates.

**Digital signature**:
A value made with a private key that shows who sent data and that it has not changed.

**Hash**:
A fixed-length value worked out from data, so that any change to the data changes the value.
_Avoid_: one-way encryption, hash encryption

**Transport Layer Security (TLS)**:
The standard protocol that protects data as it crosses a network.
_Avoid_: SSL certificate, SSL encryption

**Virtual private network (VPN)**:
A link across a public network, protected by encryption, that lets a device act as part of a private one.

### Threats and Attacks

**Phishing**:
Messages that pretend to come from someone trusted, to trick people into giving up information or running something harmful.

**Spear phishing**:
Phishing aimed at one chosen person or group, using details that make it look genuine.

**Social engineering**:
Tricking people, instead of attacking machines, into giving access or information.
_Avoid_: people hacking

**Spoofing**:
Pretending to be a trusted sender, address or device.

**Business email compromise (BEC)**:
Fraud in which an attacker uses or imitates a staff member's email to get a payment or data.

**Denial of service (DoS)**:
An attack that makes a service unusable by overloading it or breaking it.

**Distributed denial of service (DDoS)**:
A denial of service attack that comes from many machines at once.
_Avoid_: server flooding

**Man-in-the-middle attack**:
An attack in which someone secretly sits between two parties and reads or changes what passes between them.

**Injection attack**:
Feeding crafted input to a program so that it is treated as commands.

**SQL injection (SQLi)**:
Crafted input that makes a database run commands the application never intended.

**Cross-site scripting (XSS)**:
An attack that gets a website to send harmful script to its visitors' browsers.

**Cross-site request forgery (CSRF)**:
Tricking the browser of a signed-in user into sending a request the user did not intend.

**Session hijacking**:
Taking over a user's active sign-in.

**Supply chain attack**:
Attacking an organisation through a supplier, a tool or software that it relies on.
_Avoid_: vendor hack

**Insider threat**:
Harm that comes from someone with legitimate access, whether on purpose or by mistake.
_Avoid_: rogue employee, disgruntled employee

**Advanced persistent threat (APT)**:
A skilled, well-resourced attacker who stays inside a network for a long time.

**Data exfiltration**:
Copying or sending data out of an organisation without permission.

**Zero-day**:
A weakness that the vendor does not yet know about, so no update for it exists.
_Avoid_: zero-day bug

### Malicious Software

**Malware**:
Software written to harm a system, steal data or give an attacker control.
_Avoid_: computer virus, bad software

**Ransomware**:
Malware that locks or encrypts data and demands payment to give it back.

**Worm**:
Malware that spreads from system to system by itself, with no one opening anything.

**Trojan**:
Malware hidden inside a program that looks useful.

**Spyware**:
Software that secretly watches what a user does and sends it on.

**Botnet**:
A group of infected devices that an attacker controls from a distance.

**Backdoor**:
A hidden way into a system that skips the normal sign-in.

### Network and Infrastructure

**Firewall**:
A control that allows or blocks network traffic according to rules.

**Allowlist**:
A list of items approved for use, where anything not on it is refused.
_Avoid_: whitelist

**Blocklist**:
A list of items refused, where everything not on it is allowed.
_Avoid_: blacklist

**Network segmentation**:
Splitting a network into separate zones, so that a breach in one zone does not reach all of them.

**Demilitarised zone (DMZ)**:
A network zone between the internet and the internal network that holds public-facing services.

**Intrusion detection system (IDS)**:
A tool that watches traffic or systems for signs of attack and raises an alert.

**Intrusion prevention system (IPS)**:
A tool like an intrusion detection system that also blocks the attack it finds.

**Endpoint**:
A device, such as a laptop, phone or server, that connects to a network.

**Endpoint detection and response (EDR)**:
Software on a device that spots suspicious activity and reacts to it.

**Sandbox**:
A sealed space in which untrusted software can run without touching the rest of the system.

**Hardening**:
Reducing a system's weak points by removing what it does not need and tightening its settings.

**Patch**:
A software update that corrects a weakness or a fault.

**Patch management**:
Finding, testing and applying software updates on a regular schedule.

**Domain Name System (DNS)**:
The service that turns names, such as web addresses, into the numbers that computers use.

**Remote access**:
Reaching a system or network from outside its normal location.

**Bring your own device (BYOD)**:
Letting staff use their own phones or laptops for work.

**Internet of Things (IoT)**:
Everyday devices, such as cameras and sensors, that connect to the internet.

**Shadow IT**:
Technology that staff use for work without the approval of the IT or security team.

### Application and Data Security

**Application security**:
The practices that keep software free of weaknesses throughout its life.

**Software bill of materials (SBOM)**:
A list of the components and libraries that make up a piece of software.

**Input validation**:
Checking that data entered into a system has the right type and size before it is used.

**Application programming interface (API)**:
A defined way for one program to ask another for data or actions.

**API key**:
A secret value that identifies the program calling an interface.

**Secrets management**:
Storing and handing out passwords, keys and tokens in a controlled way.

**Data loss prevention (DLP)**:
Tools and rules that stop sensitive data leaving the place it should stay.

**Data retention**:
How long information is kept before it is deleted.

**Data sovereignty**:
The rule that data is subject to the laws of the country where it is stored.

**Backup**:
A copy of data kept apart from the original, so that it can be restored after a loss.

### Monitoring and Response

**Security information and event management (SIEM)**:
A tool that gathers logs from many systems and looks for signs of attack.

**Security operations centre (SOC)**:
The team, and the place, that watches for security events and responds to them.

**Log**:
A record of events that happen on a system.

**Audit trail**:
A record of who did what and when, kept so that actions can be checked later.

**Incident response**:
The planned steps to detect, contain, clear and learn from a security incident.

**Containment**:
Limiting how far an incident spreads while it is dealt with.

**Digital forensics**:
Collecting and examining digital evidence so that it can be relied on.

**Indicator of compromise (IoC)**:
A sign, such as a file hash or an address, that a system may have been attacked.

**Threat intelligence**:
Information about attackers and their methods that helps defenders prepare.

**Threat hunting**:
Searching a network for attackers that automatic tools have missed.

**Red team**:
A group that acts as an attacker to test an organisation's defences.

**Vulnerability scan**:
An automated check of systems for known weaknesses.

**Vulnerability management**:
Finding, rating and correcting weaknesses on a regular cycle.

**Common Vulnerabilities and Exposures (CVE)**:
A public list that gives each known security weakness a standard identifier.

**Common Vulnerability Scoring System (CVSS)**:
A standard way of rating the severity of a weakness from 0 to 10.

**Disaster recovery (DR)**:
Restoring systems and data after a major failure or attack.

**Business continuity**:
Keeping critical services running, or restoring them quickly, during and after a disruption.

**Recovery time objective (RTO)**:
The longest a service may be down before the harm becomes too great.

**Recovery point objective (RPO)**:
The most data, measured in time, that can be lost.

### Governance and Assurance

**Security policy**:
A written statement of what an organisation requires to protect its information.

**Security awareness training**:
Teaching staff to spot and handle threats such as phishing.

**Risk appetite**:
How much risk an organisation is willing to accept to reach its goals.

**Risk log**:
A record of identified risks with their ratings, owners and treatments.
_Avoid_: risk list

**Risk assessment**:
Working out what could go wrong, how likely it is and how much it would matter.
_Avoid_: danger check

**Risk treatment**:
Choosing how to deal with a risk: reduce it, accept it, avoid it or transfer it.

**Compensating control**:
A different control used when the required one cannot be applied, which gives similar protection.

**Security audit**:
A check, made by someone outside the team, that an organisation follows its own security rules and standards.

**Essential Eight**:
The eight mitigation strategies from the Australian Signals Directorate that form a first line of defence against common attacks.

**Information Security Manual (ISM)**:
The Australian Government's cyber security guidance, published by the Australian Signals Directorate.

**NIST Cybersecurity Framework (CSF)**:
A voluntary framework that groups security work into six functions, running from governing and identifying through to responding and recovering.

**ISO/IEC 27001**:
An international standard for running an information security management system.

**Privacy impact assessment (PIA)**:
A study of how a project handles personal information and what privacy risks it creates.

**Notifiable data breach**:
A breach likely to cause serious harm, which must be reported to the people affected and to the regulator.

### Cloud and Platforms

**Shared responsibility model**:
The split of security duties between a cloud provider and its customer.

**Software as a service (SaaS)**:
Software that a provider runs and manages and that customers use over the internet.

**Infrastructure as code (IaC)**:
Setting up systems by writing files that a tool applies, so that setups can be repeated and reviewed.

## Substitutions

Each pair below is a term and the words the checker refuses in its place.

**Threat model**:
The structured list of threats to a solution.
_Avoid_: threat list, danger list

**Threat actor**:
Who or what carries out a threat. Never "hacker" as a general term. The bare word is refused.
_Avoid_: bad guy, hacker

**Trust boundary**:
Where the level of trust changes between components.
_Avoid_: trust line, security wall

**Residual risk**:
Risk with the recommended controls in place.
_Avoid_: leftover risk, remaining danger

**Risk rating**:
One of Very Low, Low, Moderate, High, Very High. A risk score is allowed only where a number is shown, so the bare words are refused and the rating is used.
_Avoid_: risk score, danger level

**Control**:
A safeguard from a named control library (for example NIST CSF 2.0).
_Avoid_: fix, protection measure

**Penetration test**:
Written in full in client-facing copy.
_Avoid_: pen test, hack test

**Vulnerability**:
A weakness that can be exploited. Bug is refused in a security sense, and the bare word is refused.
_Avoid_: bug, hole

## Claims We Never Make

A security reader distrusts absolute claims. The checker refuses these words. The line under each term says what to write.

**A measured statement of what is protected, and against what**:
No absolute claim of safety.
_Avoid_: 100% secure, fully secure, unhackable, hack-proof, bulletproof, military-grade, bank-grade, guaranteed secure, zero risk, risk-free <!-- language-ok -->

**Nothing stored**:
Zero data retention is a vendor term with a contractual meaning. For the page itself, say that nothing is stored.
_Avoid_: zero data retention

**Assessed against a named standard**:
Compliant is refused as a claim about a customer's system, and the bare word is refused.
_Avoid_: compliant

**A named certificate**:
Certified is allowed only beside the named certificate, and the bare word is refused.
_Avoid_: certified

**What the model does**:
Say what the model does in the product.
_Avoid_: AI-powered security

## Words That Need Their Evidence

These words are allowed only next to the fact that backs them, in the same sentence or the next one. Nothing before the word counts, and nothing further on counts. The checker looks for a marker from the line under each word. It refuses the word as a glossary finding when no marker is in that window. A marker is a plain word or phrase, and the match ignores case. The three words are on no _Avoid_ line, because they are allowed when the fact is there.

**encrypted**:
Name the protection, for example "over TLS".
_Evidence_: TLS, HTTPS, SSH, IPsec, AES, RSA, at rest, in transit, end-to-end, VPN

**independent**:
Name who is independent of whom, for example "of the delivery team".
_Evidence_: of the vendor, of the delivery team, of the system owner, external auditor, accredited assessor, certification body

**verified**:
Name what verified it, for example "by a SHA-256 checksum".
_Evidence_: SHA-256, checksum, digital signature, penetration test, code review, peer review, vulnerability scan, audit, automated test
