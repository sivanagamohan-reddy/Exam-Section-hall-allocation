from django.core.management.base import BaseCommand

from apps.accounts.models import User


class Command(BaseCommand):
    help = 'Create or update demo users for all roles.'

    def handle(self, *args, **options):
        password = 'SecurePass@1234'
        users = [
            ('exam1', 'examination', 'Examination User'),
            ('acoord1', 'academic_coordinator', 'Academic Coordinator User'),
            ('invigilator1', 'invigilator', 'Invigilator User'),
            ('student1', 'student', 'Student User'),
        ]

        for username, role, first_name in users:
            user, created = User.objects.get_or_create(
                username=username,
                defaults={
                    'role': role,
                    'first_name': first_name,
                    'is_active': True,
                },
            )

            user.role = role
            user.first_name = first_name
            user.set_password(password)
            user.save()

            action = 'Created' if created else 'Updated'
            self.stdout.write(self.style.SUCCESS(f'{action}: {username} ({role})'))

        self.stdout.write(self.style.WARNING(f'Demo password for all users: {password}'))
